import 'dart:io';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:studions/models/workspace_file.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:studions/widgets/pdf_viewer_widget.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;

/// Files widget for workspace file sharing
class WorkspaceFilesWidget extends StatefulWidget {
  final String workspaceId;

  const WorkspaceFilesWidget({super.key, required this.workspaceId});

  @override
  State<WorkspaceFilesWidget> createState() => _WorkspaceFilesWidgetState();
}

class _WorkspaceFilesWidgetState extends State<WorkspaceFilesWidget> {
  final WorkspaceFileService _fileService = WorkspaceFileService();
  final ImagePicker _imagePicker = ImagePicker();

  List<WorkspaceFile> _files = [];
  bool _isLoading = true;
  bool _isUploading = false;
  String _filterType = 'all'; // 'all', 'image', 'document', 'other'

  @override
  void initState() {
    super.initState();
    _loadFiles();
    // TEMPORARY: Regenerate signed URLs for existing files (run once, then remove)
    _regenerateUrls();
  }

  Future<void> _regenerateUrls() async {
    try {
      await _fileService.regenerateSignedUrls(widget.workspaceId);
      print('✅ Signed URLs regenerated successfully');
    } catch (e) {
      print('❌ Error regenerating URLs: $e');
    }
  }

  Future<void> _loadFiles() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final files = await _fileService.getFiles(widget.workspaceId);
      if (!mounted) return;
      setState(() {
        _files = files;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showError('Error loading files: $e');
    }
  }

  List<WorkspaceFile> get _filteredFiles {
    if (_filterType == 'all') return _files;
    return _files.where((f) {
      switch (_filterType) {
        case 'image':
          return f.isImage;
        case 'document':
          return f.isDocument;
        default:
          return !f.isImage && !f.isDocument;
      }
    }).toList();
  }

  Future<void> _pickAndUploadFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) return;

      final platformFile = result.files.first;

      setState(() => _isUploading = true);

      if (kIsWeb) {
        // Web: use bytes directly
        if (platformFile.bytes != null) {
          await _fileService.uploadFileFromBytes(
            workspaceId: widget.workspaceId,
            bytes: platformFile.bytes!,
            fileName: platformFile.name,
          );
        }
      } else {
        // Mobile/Desktop: use file path
        if (platformFile.path != null) {
          await _fileService.uploadFile(
            workspaceId: widget.workspaceId,
            file: File(platformFile.path!),
          );
        }
      }

      await _loadFiles();
      if (!mounted) return;
      _showSuccess('File uploaded successfully');
    } catch (e) {
      if (!mounted) return;
      _showError('Error uploading file: $e');
    } finally {
      if (!mounted) return;
      setState(() => _isUploading = false);
    }
  }

  Future<void> _pickAndUploadImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null) return;

      if (!mounted) return;
      setState(() => _isUploading = true);

      // Get bytes from the image
      var bytes = await image.readAsBytes();
      var fileName = image.name;

      // Check if it's a HEIC file and convert it
      final extension = path.extension(fileName).toLowerCase();
      if (extension == '.heic' || extension == '.heif') {
        try {
          // Compress and convert HEIC to JPG using flutter_image_compress
          final compressedBytes = await FlutterImageCompress.compressWithFile(
            image.path,
            format: CompressFormat.jpeg,
            quality: 85,
          );

          if (compressedBytes != null) {
            bytes = compressedBytes;
            fileName = fileName.replaceAll(
                RegExp(r'\.(heic|heif)$', caseSensitive: false), '.jpg');
          }
        } catch (e) {
          if (!mounted) return;
          _showError('Error converting HEIC image: $e');
          if (!mounted) return;
          setState(() => _isUploading = false);
          return;
        }
      }

      await _fileService.uploadFileFromBytes(
        workspaceId: widget.workspaceId,
        bytes: bytes,
        fileName: fileName,
      );

      await _loadFiles();
      if (!mounted) return;
      _showSuccess('Image uploaded successfully');
    } catch (e) {
      if (!mounted) return;
      _showError('Error uploading image: $e');
    } finally {
      if (!mounted) return;
      setState(() => _isUploading = false);
    }
  }

  Future<void> _deleteFile(WorkspaceFile file) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete File'),
        content: Text('Are you sure you want to delete "${file.fileName}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _fileService.deleteFile(file);
        await _loadFiles();
        _showSuccess('File deleted');
      } catch (e) {
        _showError('Error deleting file: $e');
      }
    }
  }

  Future<void> _openFile(WorkspaceFile file) async {
    // Open PDFs in-app
    if (file.mimeType == 'application/pdf') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PdfViewerWidget(
            pdfUrl: file.fileUrl,
            fileName: file.fileName,
          ),
        ),
      );
      return;
    }

    // Open other files externally
    final uri = Uri.parse(file.fileUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showError('Could not open file');
    }
  }

  void _showImagePreview(WorkspaceFile file) {
    final imageFiles = _filteredFiles.where((f) => f.isImage).toList();
    final currentIndex = imageFiles.indexWhere((f) => f.id == file.id);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            // Carousel slider for images
            CarouselSlider(
              options: CarouselOptions(
                height: MediaQuery.of(context).size.height * 0.7,
                enableInfiniteScroll: imageFiles.length > 1,
                enlargeCenterPage: true,
                autoPlay: false,
                viewportFraction: 1.0,
                initialPage: currentIndex >= 0 ? currentIndex : 0,
              ),
              items: imageFiles.map((imageFile) {
                return Image.network(
                  imageFile.fileUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      color: Colors.black.withValues(alpha: 0.5),
                      child: const Center(
                        child: CircularProgressIndicator(),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.black.withValues(alpha: 0.5),
                      child: const Center(
                        child: Icon(Icons.broken_image, size: 64),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
            // Close button
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 32),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            // Image info at bottom
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      file.fileName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${file.formattedSize} • Uploaded ${timeago.format(file.uploadedAt)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    if (imageFiles.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${currentIndex + 1} of ${imageFiles.length} images',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showUploadOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.backgroundCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              'Upload File',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildUploadOption(
                  icon: Icons.image_outlined,
                  label: 'Photo',
                  onTap: () {
                    Navigator.pop(context);
                    _pickAndUploadImage();
                  },
                ),
                _buildUploadOption(
                  icon: Icons.insert_drive_file_outlined,
                  label: 'File',
                  onTap: () {
                    Navigator.pop(context);
                    _pickAndUploadFile();
                  },
                ),
              ],
            ),
            const Gap(16),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 100,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, size: 40, color: AppColors.primaryGreen),
            const Gap(8),
            Text(label),
          ],
        ),
      ),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.error),
      );
    }
  }

  void _showSuccess(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.success),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter bar
        _buildFilterBar(),

        // Files grid/list
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _filteredFiles.isEmpty
                  ? _buildEmptyState()
                  : RefreshIndicator(
                      onRefresh: _loadFiles,
                      child: _buildFilesGrid(),
                    ),
        ),

        // Upload button
        _buildUploadArea(),
      ],
    );
  }

  Widget _buildFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _buildFilterChip('all', 'All'),
          _buildFilterChip('image', 'Images'),
          _buildFilterChip('document', 'Documents'),
          _buildFilterChip('other', 'Other'),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String type, String label) {
    final isSelected = _filterType == type;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _filterType = type);
        },
        selectedColor: AppColors.primaryGreen.withValues(alpha: 0.2),
        checkmarkColor: AppColors.primaryGreen,
        backgroundColor: AppColors.surfaceLight,
        labelStyle: TextStyle(
          color: isSelected ? AppColors.primaryGreen : AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_outlined,
              size: 64,
              color: AppColors.textMuted,
            ),
            const Gap(16),
            Text(
              'No Files Yet',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(8),
            Text(
              'Upload files to share with your team',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilesGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: _filteredFiles.length,
      itemBuilder: (context, index) {
        final file = _filteredFiles[index];
        return _buildFileCard(file);
      },
    );
  }

  Widget _buildFileCard(WorkspaceFile file) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (file.isImage) {
            _showImagePreview(file);
          } else if (file.mimeType == 'application/pdf') {
            _openFile(file); // Opens in-app PDF viewer
          } else {
            _openFile(file);
          }
        },
        onLongPress: () => _showFileOptions(file),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preview area
            Expanded(
              child: file.isImage
                  ? Image.network(
                      file.fileUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Container(
                          color: AppColors.surface,
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: AppColors.surface,
                          child: const Center(
                            child: Icon(Icons.broken_image, size: 48),
                          ),
                        );
                      },
                    )
                  : Container(
                      color: AppColors.surface,
                      child: Center(
                        child: Icon(
                          _getFileIcon(file.fileType),
                          size: 48,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ),
            ),

            // File info
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.fileName,
                    style: Theme.of(context).textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Gap(4),
                  Text(
                    '${file.formattedSize} • ${timeago.format(file.uploadedAt)}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFileOptions(WorkspaceFile file) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.backgroundCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              file.fileName,
              style: Theme.of(context).textTheme.labelLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Gap(16),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open'),
              onTap: () {
                Navigator.pop(context);
                _openFile(file);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.error),
              title: const Text('Delete',
                  style: TextStyle(color: AppColors.error)),
              onTap: () {
                Navigator.pop(context);
                _deleteFile(file);
              },
            ),
            const Gap(16),
          ],
        ),
      ),
    );
  }

  IconData _getFileIcon(WorkspaceFileType type) {
    switch (type) {
      case WorkspaceFileType.image:
        return Icons.image_outlined;
      case WorkspaceFileType.document:
        return Icons.description_outlined;
      case WorkspaceFileType.video:
        return Icons.video_file_outlined;
      case WorkspaceFileType.audio:
        return Icons.audio_file_outlined;
      case WorkspaceFileType.other:
        return Icons.insert_drive_file_outlined;
    }
  }

  Widget _buildUploadArea() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.backgroundCard,
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ElevatedButton.icon(
          onPressed: _isUploading ? null : _showUploadOptions,
          icon: _isUploading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.backgroundDark,
                  ),
                )
              : const Icon(Icons.upload_file),
          label: Text(_isUploading ? 'Uploading...' : 'Upload File'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 50),
          ),
        ),
      ),
    );
  }
}
