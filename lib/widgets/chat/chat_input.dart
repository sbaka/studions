import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:studions/theme/app_theme.dart';

/// Message input widget for chat
class ChatInput extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  final VoidCallback onAttachFile;
  final VoidCallback onCamera;

  const ChatInput({
    super.key,
    required this.controller,
    required this.isSending,
    required this.onSend,
    required this.onAttachFile,
    required this.onCamera,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Message input field
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    // Attachment button
                    IconButton(
                      icon: const Icon(Icons.attach_file, size: 22),
                      color: const Color(0xFF718096),
                      onPressed: isSending ? null : onAttachFile,
                      padding: const EdgeInsets.all(8),
                    ),

                    // Text input
                    Expanded(
                      child: TextField(
                        controller: controller,
                        decoration: const InputDecoration(
                          hintText: 'Type a message...',
                          hintStyle: TextStyle(
                            color: Color(0xFFA0AEC0),
                            fontSize: 15,
                          ),
                          fillColor: Color(0xFFF5F5F5),
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF2D3748),
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        enabled: !isSending,
                        maxLines: 5,
                        minLines: 1,
                      ),
                    ),

                    // Camera button
                    IconButton(
                      icon: const Icon(Icons.camera_alt, size: 22),
                      color: const Color(0xFF718096),
                      onPressed: isSending ? null : onCamera,
                      padding: const EdgeInsets.all(8),
                    ),
                  ],
                ),
              ),
            ),

            const Gap(12),

            // Voice/Send button
            Container(
              decoration: BoxDecoration(
                color: controller.text.trim().isEmpty
                    ? AppColors.primaryGreen.withValues(alpha: 0.7)
                    : AppColors.primaryGreen,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (controller.text.trim().isEmpty
                            ? AppColors.primaryGreen.withValues(alpha: 0.7)
                            : AppColors.primaryGreen)
                        .withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                icon: isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        controller.text.trim().isEmpty ? Icons.mic : Icons.send,
                        size: 22,
                      ),
                color: Colors.white,
                onPressed: isSending
                    ? null
                    : controller.text.trim().isEmpty
                        ? null // Voice recording not implemented yet
                        : onSend,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
