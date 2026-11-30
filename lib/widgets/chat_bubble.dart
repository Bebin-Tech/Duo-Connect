import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'private_image.dart';
import '../config/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/message_model.dart';
import 'voice_message_player.dart';
import 'file_message_card.dart';

class ChatBubble extends StatelessWidget {
  final MessageModel message;
  final bool isSender;
  final Function(MessageModel) onReply;
  final Function(MessageModel) onEdit;
  final Function(MessageModel) onDelete;
  final Function(String imageUrl) onImageTap;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isSender,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onImageTap,
  });

  void _showContextMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(ctx);
                  onReply(message);
                },
              ),
              if (message.type == MessageType.text && !message.isDeleted)
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy Text'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: message.content));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Message copied to clipboard'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              if (isSender &&
                  message.type == MessageType.text &&
                  !message.isDeleted)
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Edit Message'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onEdit(message);
                  },
                ),
              if (isSender && !message.isDeleted)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Delete Message',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    onDelete(message);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusIcon(BuildContext context) {
    switch (message.status) {
      case MessageStatus.sending:
        return const Icon(
          Icons.access_time_rounded,
          size: 13,
          color: Colors.white70,
        );
      case MessageStatus.sent:
        return const Icon(Icons.check_rounded, size: 14, color: Colors.white70);
      case MessageStatus.delivered:
        return const Icon(
          Icons.done_all_rounded,
          size: 14,
          color: Colors.white70,
        );
      case MessageStatus.read:
        return const Icon(
          Icons.done_all_rounded,
          size: 14,
          color: Color(0xFF38BDF8),
        ); // Cyan ticks
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isSender
        ? (isDark ? AppTheme.darkSenderBubble : AppTheme.lightSenderBubble)
        : (isDark ? AppTheme.darkReceiverBubble : AppTheme.lightReceiverBubble);

    final textColor = isSender
        ? Colors.white
        : (isDark ? Colors.white : Colors.black87);

    final subTextColor = isSender ? Colors.white70 : Colors.grey;

    return Dismissible(
      key: Key('reply_${message.id}'),
      direction: DismissDirection.startToEnd,
      confirmDismiss: (direction) async {
        onReply(message);
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.reply_rounded, color: AppTheme.primaryColor),
      ),
      child: GestureDetector(
        onLongPress: () => _showContextMenu(context),
        child: Align(
          alignment: isSender ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isSender ? 18 : 4),
                bottomRight: Radius.circular(isSender ? 4 : 18),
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
              crossAxisAlignment: isSender
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Reply Quote Preview
                if (message.replyToContent != null &&
                    message.replyToContent!.isNotEmpty) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          color: isSender
                              ? Colors.white
                              : AppTheme.primaryColor,
                          width: 3.5,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.replyToSender?.split('@').first ?? 'Partner',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSender
                                ? Colors.white
                                : AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          message.replyToContent!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: subTextColor),
                        ),
                      ],
                    ),
                  ),
                ],

                // Deleted Message Display
                if (message.isDeleted) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.block_rounded, size: 15, color: subTextColor),
                      const SizedBox(width: 6),
                      Text(
                        'This message was deleted',
                        style: TextStyle(
                          color: subTextColor,
                          fontStyle: FontStyle.italic,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // Image Message
                  if (message.type == MessageType.image &&
                      message.fileUrl != null) ...[
                    GestureDetector(
                      onTap: () => onImageTap(message.fileUrl!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Hero(
                          tag: 'img_${message.id}',
                          child: PrivateImage(
                            imageUrl: message.fileUrl!,
                            fit: BoxFit.cover,
                            placeholder: (ctx, url) => Container(
                              height: 180,
                              color: Colors.black12,
                              child: const Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            errorWidget: (ctx, url, err) => Container(
                              height: 180,
                              color: Colors.black12,
                              child: const Icon(
                                Icons.broken_image_rounded,
                                size: 40,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (message.content.isNotEmpty &&
                        message.content != message.fileName) ...[
                      const SizedBox(height: 6),
                      Text(
                        message.content,
                        style: TextStyle(color: textColor, fontSize: 15),
                      ),
                    ],
                  ]
                  // Audio Voice Note
                  else if (message.type == MessageType.audio &&
                      message.fileUrl != null) ...[
                    VoiceMessagePlayer(
                      messageId: message.id,
                      audioUrl: message.fileUrl!,
                      durationSeconds: message.audioDurationSeconds ?? 0,
                      isSender: isSender,
                    ),
                  ]
                  // Documents and videos open through compatible Android apps.
                  else if ((message.type == MessageType.document ||
                          message.type == MessageType.video) &&
                      message.fileUrl != null) ...[
                    FileMessageCard(
                      fileName: message.fileName ?? 'Document',
                      fileSize: message.fileSize,
                      fileUrl: message.fileUrl!,
                      isSender: isSender,
                    ),
                  ]
                  // Regular Text Message
                  else ...[
                    Text(
                      message.content,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],

                const SizedBox(height: 4),

                // Footer: Timestamp, Edited tag, Status ticks
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.isEdited && !message.isDeleted) ...[
                      Text(
                        'edited ',
                        style: TextStyle(
                          fontSize: 10,
                          color: subTextColor,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    Text(
                      DateFormatter.formatMessageTime(message.timestamp),
                      style: TextStyle(fontSize: 10.5, color: subTextColor),
                    ),
                    if (isSender && !message.isDeleted) ...[
                      const SizedBox(width: 4),
                      _buildStatusIcon(context),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
