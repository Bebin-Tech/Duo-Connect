import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import '../config/app_theme.dart';
import '../models/message_model.dart';
import '../core/utils/date_formatter.dart';

class ChatInputBar extends StatefulWidget {
  final Future<bool> Function(String text) onSendText;
  final Function(File file, MessageType type) onSendFile;
  final Future<bool> Function() onStartAudioRecording;
  final Function() onStopAndSendAudioRecording;
  final Function() onCancelAudioRecording;
  final Function(bool isTyping) onTypingChanged;
  final MessageModel? replyingMessage;
  final VoidCallback onCancelReply;
  final bool isRecordingAudio;
  final int recordingDurationSeconds;
  final bool isUploading;

  const ChatInputBar({
    super.key,
    required this.onSendText,
    required this.onSendFile,
    required this.onStartAudioRecording,
    required this.onStopAndSendAudioRecording,
    required this.onCancelAudioRecording,
    required this.onTypingChanged,
    required this.replyingMessage,
    required this.onCancelReply,
    required this.isRecordingAudio,
    required this.recordingDurationSeconds,
    required this.isUploading,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();
  bool _showEmojiPicker = false;
  bool _hasText = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _textController.addListener(() {
      final has = _textController.text.trim().isNotEmpty;
      if (has != _hasText) {
        setState(() {
          _hasText = has;
        });
      }
      widget.onTypingChanged(has);
    });

    _focusNode.addListener(() {
      if (_focusNode.hasFocus && _showEmojiPicker) {
        setState(() {
          _showEmojiPicker = false;
        });
      }
    });
  }

  Future<void> _handleSend() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _saving) return;
    _saving = true;
    try {
      final saved = await widget.onSendText(text);
      if (saved && mounted && _textController.text.trim() == text) {
        _textController.clear();
        widget.onTypingChanged(false);
      }
    } finally {
      _saving = false;
    }
  }

  void _showAttachmentModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildAttachmentItem(
                      icon: Icons.camera_alt_rounded,
                      color: Colors.pinkAccent,
                      label: 'Camera',
                      onTap: () async {
                        Navigator.pop(ctx);
                        final picked = await _imagePicker.pickImage(
                          source: ImageSource.camera,
                        );
                        if (picked != null) {
                          widget.onSendFile(
                            File(picked.path),
                            MessageType.image,
                          );
                        }
                      },
                    ),
                    _buildAttachmentItem(
                      icon: Icons.image_rounded,
                      color: Colors.purpleAccent,
                      label: 'Gallery',
                      onTap: () async {
                        Navigator.pop(ctx);
                        final picked = await _imagePicker.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (picked != null) {
                          widget.onSendFile(
                            File(picked.path),
                            MessageType.image,
                          );
                        }
                      },
                    ),
                    _buildAttachmentItem(
                      icon: Icons.videocam_rounded,
                      color: Colors.teal,
                      label: 'Video',
                      onTap: () async {
                        Navigator.pop(ctx);
                        final picked = await _imagePicker.pickVideo(
                          source: ImageSource.gallery,
                        );
                        if (picked != null) {
                          widget.onSendFile(
                            File(picked.path),
                            MessageType.video,
                          );
                        }
                      },
                    ),
                    _buildAttachmentItem(
                      icon: Icons.insert_drive_file_rounded,
                      color: const Color(0xFF6366F1),
                      label: 'Document',
                      onTap: () async {
                        Navigator.pop(ctx);
                        final result = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: [
                            'pdf',
                            'doc',
                            'docx',
                            'xls',
                            'xlsx',
                            'ppt',
                            'pptx',
                            'zip',
                            'rar',
                            'txt',
                          ],
                        );
                        if (result != null &&
                            result.files.single.path != null) {
                          widget.onSendFile(
                            File(result.files.single.path!),
                            MessageType.document,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAttachmentItem({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Upload Progress Indicator
        if (widget.isUploading) const LinearProgressIndicator(minHeight: 2.5),

        // Reply Preview Bar
        if (widget.replyingMessage != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context).cardColor,
            child: Row(
              children: [
                const Icon(
                  Icons.reply_rounded,
                  color: AppTheme.primaryColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Replying to ${widget.replyingMessage!.senderEmail.split('@').first}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      Text(
                        widget.replyingMessage!.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: widget.onCancelReply,
                ),
              ],
            ),
          ),

        // Main Input Row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          color: Theme.of(context).scaffoldBackgroundColor,
          child: widget.isRecordingAudio
              // Audio Recording View
              ? Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                      ),
                      onPressed: widget.onCancelAudioRecording,
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.fiber_manual_record_rounded,
                      color: Colors.red,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      DateFormatter.formatCallDuration(
                        widget.recordingDurationSeconds,
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(
                        Icons.send_rounded,
                        color: AppTheme.primaryColor,
                      ),
                      onPressed: widget.onStopAndSendAudioRecording,
                    ),
                  ],
                )
              // Standard Input View
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      icon: Icon(
                        _showEmojiPicker
                            ? Icons.keyboard_rounded
                            : Icons.emoji_emotions_outlined,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        if (_showEmojiPicker) {
                          _focusNode.requestFocus();
                        } else {
                          _focusNode.unfocus();
                        }
                        setState(() {
                          _showEmojiPicker = !_showEmojiPicker;
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.attach_file_rounded,
                        color: Colors.grey,
                      ),
                      onPressed: _showAttachmentModal,
                    ),
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 120),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: TextField(
                          controller: _textController,
                          focusNode: _focusNode,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'End-to-End Encrypted Message',
                            hintStyle: TextStyle(
                              color: Colors.grey,
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _hasText
                        ? IconButton(
                            icon: const Icon(
                              Icons.send_rounded,
                              color: AppTheme.primaryColor,
                            ),
                            onPressed: _handleSend,
                          )
                        : IconButton(
                            icon: const Icon(
                              Icons.mic_rounded,
                              color: AppTheme.primaryColor,
                            ),
                            onPressed: widget.onStartAudioRecording,
                          ),
                  ],
                ),
        ),

        // Emoji Keyboard Panel
        if (_showEmojiPicker)
          SizedBox(
            height: 260,
            child: EmojiPicker(
              textEditingController: _textController,
              config: Config(
                height: 256,
                checkPlatformCompatibility: true,
                emojiViewConfig: EmojiViewConfig(
                  backgroundColor: Theme.of(context).cardColor,
                  columns: 7,
                  emojiSizeMax: 28,
                ),
                categoryViewConfig: CategoryViewConfig(
                  backgroundColor: Theme.of(context).cardColor,
                  indicatorColor: AppTheme.primaryColor,
                  iconColorSelected: AppTheme.primaryColor,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}
