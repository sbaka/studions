import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:studions/models/workspace_file.dart';
import 'package:studions/models/workspace_message.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:studions/widgets/chat/chat_date_separator.dart';
import 'package:studions/widgets/chat/chat_empty_state.dart';
import 'package:studions/widgets/chat/chat_image_preview.dart';
import 'package:studions/widgets/chat/chat_input.dart';
import 'package:studions/widgets/chat/chat_message_bubble.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;

/// Chat widget for workspace with realtime messaging
class WorkspaceChatWidget extends StatefulWidget {
  final String workspaceId;

  const WorkspaceChatWidget({super.key, required this.workspaceId});

  @override
  State<WorkspaceChatWidget> createState() => _WorkspaceChatWidgetState();
}

class _WorkspaceChatWidgetState extends State<WorkspaceChatWidget> {
  final WorkspaceChatService _chatService = WorkspaceChatService();
  final WorkspaceFileService _fileService = WorkspaceFileService();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  List<WorkspaceMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  RealtimeChannel? _subscription;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _subscribeToMessages();
    // Listen to text changes to update button state
    _messageController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _unsubscribe();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() => _isLoading = true);

    try {
      final messages = await _chatService.getMessages(widget.workspaceId);
      setState(() {
        _messages = messages.reversed.toList();
        _isLoading = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Error loading messages: $e');
    }
  }

  void _subscribeToMessages() {
    _subscription = _chatService.subscribeToMessages(
      widget.workspaceId,
      onNewMessage: (message) {
        setState(() {
          _messages.add(message);
        });
        _scrollToBottom();
      },
      onMessageUpdated: (message) {
        setState(() {
          final index = _messages.indexWhere((m) => m.id == message.id);
          if (index != -1) {
            _messages[index] = message;
          }
        });
      },
      onMessageDeleted: (messageId) {
        setState(() {
          _messages.removeWhere((m) => m.id == messageId);
        });
      },
    );
  }

  Future<void> _unsubscribe() async {
    if (_subscription != null) {
      await _chatService.unsubscribeFromMessages(_subscription!);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();

    try {
      await _chatService.sendMessage(
        workspaceId: widget.workspaceId,
        content: content,
      );
    } catch (e) {
      _messageController.text = content; // Restore message on error
      _showError('Error sending message: $e');
    } finally {
      setState(() => _isSending = false);
    }
  }

  Future<void> _pickAndSendImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null) return;

      setState(() => _isSending = true);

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
          _showError('Error converting HEIC image: $e');
          setState(() => _isSending = false);
          return;
        }
      }

      // Upload image
      final file = await _fileService.uploadFileFromBytes(
        workspaceId: widget.workspaceId,
        bytes: bytes,
        fileName: fileName,
      );

      // Send message with image
      await _chatService.sendMessage(
        workspaceId: widget.workspaceId,
        content: '📷 Shared an image',
        imageUrl: file.fileUrl,
      );
    } catch (e) {
      _showError('Error sharing image: $e');
    } finally {
      setState(() => _isSending = false);
    }
  }

  Future<void> _pickAndSendImageFromCamera() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null) return;

      setState(() => _isSending = true);

      // Get bytes from the image
      var bytes = await image.readAsBytes();
      var fileName = image.name;

      // Upload image
      final file = await _fileService.uploadFileFromBytes(
        workspaceId: widget.workspaceId,
        bytes: bytes,
        fileName: fileName,
      );

      // Send message with image
      await _chatService.sendMessage(
        workspaceId: widget.workspaceId,
        content: '📷 Shared an image',
        imageUrl: file.fileUrl,
      );
    } catch (e) {
      _showError('Error sharing image: $e');
    } finally {
      setState(() => _isSending = false);
    }
  }

  Future<void> _deleteMessage(WorkspaceMessage message) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Message'),
        content: const Text('Are you sure you want to delete this message?'),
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
        await _chatService.deleteMessage(message.id);
      } catch (e) {
        _showError('Error deleting message: $e');
      }
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Messages list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const ChatEmptyState()
                    : _buildMessagesList(),
          ),

          // Message input
          ChatInput(
            controller: _messageController,
            isSending: _isSending,
            onSend: _sendMessage,
            onAttachFile: _pickAndSendImage,
            onCamera: _pickAndSendImageFromCamera,
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        final previousMessage = index > 0 ? _messages[index - 1] : null;
        final showDateSeparator = previousMessage == null ||
            !_isSameDay(message.createdAt, previousMessage.createdAt);

        return Column(
          children: [
            if (showDateSeparator) ChatDateSeparator(date: message.createdAt),
            ChatMessageBubble(
              message: message,
              onLongPress:
                  message.isCurrentUser ? () => _deleteMessage(message) : null,
              onImageTap: message.imageUrl != null
                  ? () => ChatImagePreview.show(context, message.imageUrl!)
                  : null,
            ),
          ],
        );
      },
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
