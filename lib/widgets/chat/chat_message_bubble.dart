import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:studions/models/workspace_message.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:timeago/timeago.dart' as timeago;

/// Individual message bubble widget
class ChatMessageBubble extends StatelessWidget {
  final WorkspaceMessage message;
  final VoidCallback? onLongPress;
  final VoidCallback? onImageTap;

  const ChatMessageBubble({
    super.key,
    required this.message,
    this.onLongPress,
    this.onImageTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCurrentUser = message.isCurrentUser;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment:
            isCurrentUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          // Profile picture (for other users)
          if (!isCurrentUser) ...[
            _buildAvatar(),
            const Gap(12),
          ],

          // Message content
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Column(
                crossAxisAlignment: isCurrentUser
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  // Sender name
                  if (!isCurrentUser)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2, left: 4),
                      child: Text(
                        message.userName ?? 'Unknown',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.backgroundDark,
                                ),
                      ),
                    ),

                  // Message bubble
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: message.imageUrl != null
                          ? Colors.transparent
                          : (isCurrentUser
                              ? AppColors.primaryGreen
                              : const Color(0xFFF5F5F5)),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(12),
                        topRight: const Radius.circular(12),
                        bottomLeft: Radius.circular(isCurrentUser ? 12 : 4),
                        bottomRight: Radius.circular(isCurrentUser ? 4 : 12),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Image if present
                        if (message.imageUrl != null) ...[
                          GestureDetector(
                            onTap: onImageTap,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(
                                message.imageUrl!,
                                width: 200,
                                fit: BoxFit.cover,
                                loadingBuilder:
                                    (context, child, loadingProgress) {
                                  if (loadingProgress == null) return child;
                                  return Container(
                                    width: 200,
                                    height: 150,
                                    color: AppColors.surface,
                                    child: const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                },
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    width: 200,
                                    height: 150,
                                    color: AppColors.surface,
                                    child: const Center(
                                      child: Icon(Icons.broken_image),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const Gap(8),
                        ],

                        // Message text
                        Text(
                          message.content,
                          style: TextStyle(
                            color: isCurrentUser
                                ? Colors.white
                                : const Color(0xFF2D3748),
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),

                        // Edited indicator
                        if (message.editedAt != null) ...[
                          const Gap(4),
                          Text(
                            '(edited)',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: isCurrentUser
                                  ? Colors.white.withValues(alpha: 0.7)
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Timestamp
                  // Padding(
                  //   padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                  //   child: Text(
                  //     timeago.format(message.createdAt),
                  //     style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  //           fontSize: 11,
                  //           color: AppColors.textMuted,
                  //         ),
                  //   ),
                  // ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    return CircleAvatar(
      radius: 20,
      backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.2),
      backgroundImage:
          message.userAvatar != null ? NetworkImage(message.userAvatar!) : null,
      child: message.userAvatar == null
          ? Text(
              (message.userName ?? 'U')[0].toUpperCase(),
              style: const TextStyle(
                color: AppColors.primaryGreen,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            )
          : null,
    );
  }
}
