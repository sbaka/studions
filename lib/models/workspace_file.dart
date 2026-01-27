import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as path;
import 'package:supabase_flutter/supabase_flutter.dart';

/// File types for workspace files
enum WorkspaceFileType {
  image,
  document,
  video,
  audio,
  other,
}

/// Workspace file model
class WorkspaceFile {
  final String id;
  final String workspaceId;
  final String userId;
  final String fileName;
  final String fileUrl;
  final String? storagePath;
  final String? thumbnailUrl;
  final int fileSize;
  final String mimeType;
  final WorkspaceFileType fileType;
  final DateTime uploadedAt;
  final String? description;

  // User info (populated from join)
  final String? uploadedByName;
  final String? uploadedByAvatar;

  WorkspaceFile({
    required this.id,
    required this.workspaceId,
    required this.userId,
    required this.fileName,
    required this.fileUrl,
    this.storagePath,
    this.thumbnailUrl,
    required this.fileSize,
    required this.mimeType,
    required this.fileType,
    required this.uploadedAt,
    this.description,
    this.uploadedByName,
    this.uploadedByAvatar,
  });

  factory WorkspaceFile.fromMap(Map<String, dynamic> map) {
    final profile = map['profiles'] as Map<String, dynamic>?;

    return WorkspaceFile(
      id: map['id'] as String,
      workspaceId: map['workspace_id'] as String,
      userId: map['user_id'] as String,
      fileName: map['file_name'] as String,
      fileUrl: map['file_url'] as String,
      storagePath: map['storage_path'] as String?,
      thumbnailUrl: map['thumbnail_url'] as String?,
      fileSize: map['file_size'] as int,
      mimeType: map['mime_type'] as String,
      fileType: _parseFileType(map['file_type'] as String),
      uploadedAt: DateTime.parse(map['uploaded_at'] as String),
      description: map['description'] as String?,
      uploadedByName: profile?['display_name'] as String?,
      uploadedByAvatar: profile?['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'workspace_id': workspaceId,
      'user_id': userId,
      'file_name': fileName,
      'file_url': fileUrl,
      'storage_path': storagePath,
      'thumbnail_url': thumbnailUrl,
      'file_size': fileSize,
      'mime_type': mimeType,
      'file_type': fileType.name,
      'uploaded_at': uploadedAt.toIso8601String(),
      'description': description,
    };
  }

  static WorkspaceFileType _parseFileType(String type) {
    return WorkspaceFileType.values.firstWhere(
      (t) => t.name == type,
      orElse: () => WorkspaceFileType.other,
    );
  }

  /// Get formatted file size string
  String get formattedSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    if (fileSize < 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  bool get isImage => fileType == WorkspaceFileType.image;
  bool get isDocument => fileType == WorkspaceFileType.document;
  bool get isVideo => fileType == WorkspaceFileType.video;
  bool get isAudio => fileType == WorkspaceFileType.audio;
}

/// File service for workspace file operations using Supabase storage
class WorkspaceFileService {
  final SupabaseClient _client = Supabase.instance.client;
  static const String _storageBucket = 'workspace-docs';

  /// Get all files for a workspace
  Future<List<WorkspaceFile>> getFiles(String workspaceId) async {
    final response = await _client
        .from('workspace_files')
        .select('*, profiles(*)')
        .eq('workspace_id', workspaceId)
        .order('uploaded_at', ascending: false);

    return response
        .map<WorkspaceFile>((f) => WorkspaceFile.fromMap(f))
        .toList();
  }

  /// Upload a file to workspace
  Future<WorkspaceFile> uploadFile({
    required String workspaceId,
    required File file,
    String? description,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final fileName = path.basename(file.path);
    final fileExtension = path.extension(file.path).toLowerCase();
    final mimeType = _getMimeType(fileExtension);
    final fileType = _getFileType(mimeType);
    final fileSize = await file.length();

    // Generate unique storage path
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath = '$workspaceId/$userId/$timestamp-$fileName';

    // Upload to Supabase storage with proper content type
    await _client.storage.from(_storageBucket).upload(
          storagePath,
          file,
          fileOptions: FileOptions(contentType: mimeType),
        );

    // Generate signed URL (valid for 1 year)
    final fileUrl = await _client.storage
        .from(_storageBucket)
        .createSignedUrl(storagePath, 31536000); // 1 year in seconds

    // Create database record
    final fileData = {
      'workspace_id': workspaceId,
      'user_id': userId,
      'file_name': fileName,
      'file_url': fileUrl,
      'storage_path': storagePath, // Store path for regenerating URLs
      'file_size': fileSize,
      'mime_type': mimeType,
      'file_type': fileType.name,
      'uploaded_at': DateTime.now().toUtc().toIso8601String(),
      'description': description,
    };

    final response = await _client
        .from('workspace_files')
        .insert(fileData)
        .select('*, profiles(*)')
        .single();

    return WorkspaceFile.fromMap(response);
  }

  /// Upload file from bytes (for web or image picker)
  Future<WorkspaceFile> uploadFileFromBytes({
    required String workspaceId,
    required Uint8List bytes,
    required String fileName,
    String? description,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final fileExtension = path.extension(fileName).toLowerCase();
    final mimeType = _getMimeType(fileExtension);
    final fileType = _getFileType(mimeType);
    final fileSize = bytes.length;

    // Generate unique storage path
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath = '$workspaceId/$userId/$timestamp-$fileName';

    // Upload to Supabase storage with proper content type
    await _client.storage.from(_storageBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );

    // Generate signed URL (valid for 1 year)
    final fileUrl = await _client.storage
        .from(_storageBucket)
        .createSignedUrl(storagePath, 31536000); // 1 year in seconds

    // Create database record
    final fileData = {
      'workspace_id': workspaceId,
      'user_id': userId,
      'file_name': fileName,
      'file_url': fileUrl,
      'storage_path': storagePath, // Store path for regenerating URLs
      'file_size': fileSize,
      'mime_type': mimeType,
      'file_type': fileType.name,
      'uploaded_at': DateTime.now().toUtc().toIso8601String(),
      'description': description,
    };

    final response = await _client
        .from('workspace_files')
        .insert(fileData)
        .select('*, profiles(*)')
        .single();

    return WorkspaceFile.fromMap(response);
  }

  /// Delete a file
  Future<void> deleteFile(WorkspaceFile file) async {
    // Use storage_path if available, otherwise extract from URL
    String storagePath;
    if (file.storagePath != null && file.storagePath!.isNotEmpty) {
      storagePath = file.storagePath!;
    } else {
      // Fallback: extract storage path from URL
      final uri = Uri.parse(file.fileUrl);
      storagePath = uri.pathSegments
          .skipWhile((s) => s != _storageBucket)
          .skip(1)
          .join('/');
    }

    // Delete from storage
    await _client.storage.from(_storageBucket).remove([storagePath]);

    // Delete database record
    await _client.from('workspace_files').delete().eq('id', file.id);
  }

  /// Get signed URL for private file access
  Future<String> getSignedUrl(String filePath, {int expiresIn = 3600}) async {
    final response = await _client.storage
        .from(_storageBucket)
        .createSignedUrl(filePath, expiresIn);
    return response;
  }

  /// Regenerate signed URLs for all files in a workspace
  /// Call this once to fix existing files with public URLs
  Future<void> regenerateSignedUrls(String workspaceId) async {
    // Get all files for this workspace
    final response = await _client
        .from('workspace_files')
        .select('id, storage_path')
        .eq('workspace_id', workspaceId);

    final files = response as List<dynamic>;

    for (final file in files) {
      final id = file['id'] as String;
      final storagePath = file['storage_path'] as String?;

      if (storagePath != null && storagePath.isNotEmpty) {
        try {
          // Generate new signed URL (valid for 1 year)
          final newSignedUrl = await _client.storage
              .from(_storageBucket)
              .createSignedUrl(storagePath, 31536000);

          // Update the file_url in database
          await _client
              .from('workspace_files')
              .update({'file_url': newSignedUrl}).eq('id', id);
        } catch (e) {
          print('Error regenerating URL for file $id: $e');
        }
      }
    }
  }

  String _getMimeType(String extension) {
    switch (extension) {
      // Images
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.svg':
        return 'image/svg+xml';
      case '.heic':
      case '.heif':
        return 'image/heic';
      // Documents
      case '.pdf':
        return 'application/pdf';
      case '.doc':
        return 'application/msword';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.xls':
        return 'application/vnd.ms-excel';
      case '.xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case '.ppt':
        return 'application/vnd.ms-powerpoint';
      case '.pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case '.txt':
        return 'text/plain';
      // Video
      case '.mp4':
        return 'video/mp4';
      case '.mov':
        return 'video/quicktime';
      case '.avi':
        return 'video/x-msvideo';
      // Audio
      case '.mp3':
        return 'audio/mpeg';
      case '.wav':
        return 'audio/wav';
      case '.m4a':
        return 'audio/mp4';
      default:
        return 'application/octet-stream';
    }
  }

  WorkspaceFileType _getFileType(String mimeType) {
    if (mimeType.startsWith('image/')) return WorkspaceFileType.image;
    if (mimeType.startsWith('video/')) return WorkspaceFileType.video;
    if (mimeType.startsWith('audio/')) return WorkspaceFileType.audio;
    if (mimeType.contains('pdf') ||
        mimeType.contains('word') ||
        mimeType.contains('excel') ||
        mimeType.contains('spreadsheet') ||
        mimeType.contains('presentation') ||
        mimeType.contains('text')) {
      return WorkspaceFileType.document;
    }
    return WorkspaceFileType.other;
  }
}
