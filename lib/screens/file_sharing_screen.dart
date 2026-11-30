import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../core/utils/file_utils.dart';
import '../models/message_model.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/storage_service.dart';

class FileSharingScreen extends StatefulWidget {
  const FileSharingScreen({super.key});

  @override
  State<FileSharingScreen> createState() => _FileSharingScreenState();
}

class _FileSharingScreenState extends State<FileSharingScreen> {
  final ImagePicker _imagePicker = ImagePicker();

  Future<void> _shareImages() async {
    final List<XFile> images = await _imagePicker.pickMultiImage();
    for (var img in images) {
      _uploadAndSendFile(File(img.path), MessageType.image);
    }
  }

  Future<void> _shareVideo() async {
    final XFile? video = await _imagePicker.pickVideo(
      source: ImageSource.gallery,
    );
    if (video != null) {
      _uploadAndSendFile(File(video.path), MessageType.video);
    }
  }

  Future<void> _shareDocuments() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'csv',
        'zip',
        'rar',
        'txt',
        'ppt',
        'pptx',
      ],
    );

    if (result != null) {
      for (var f in result.files) {
        if (f.path != null) {
          _uploadAndSendFile(File(f.path!), MessageType.document);
        }
      }
    }
  }

  void _uploadAndSendFile(File file, MessageType type) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final chat = Provider.of<ChatProvider>(context, listen: false);
    final user = auth.currentUser;
    final partnerEmail = auth.partnerEmail ?? AppConfig.user2Email;

    if (user != null) {
      chat.sendFileMessage(
        senderId: user.uid,
        senderEmail: user.email!,
        receiverId: 'partner_id',
        receiverEmail: partnerEmail,
        file: file,
        type: type,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saving ${file.path.split(Platform.pathSeparator).last} for sending...',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = Provider.of<ChatProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final sharedFiles = chat.messages
        .where(
          (m) =>
              m.type == MessageType.document ||
              m.type == MessageType.video ||
              m.type == MessageType.image,
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('File Sharing Hub')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            // Category Buttons Grid
            const Text(
              'Share with Partner',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildShareCategoryCard(
                    icon: Icons.photo_library_rounded,
                    title: 'Photos',
                    subtitle: 'PNG, JPG, WEBP',
                    color: const Color(0xFF6366F1),
                    onTap: _shareImages,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildShareCategoryCard(
                    icon: Icons.video_collection_rounded,
                    title: 'Videos',
                    subtitle: 'MP4, MOV, MKV',
                    color: const Color(0xFFEC4899),
                    onTap: _shareVideo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildShareCategoryCard(
                    icon: Icons.picture_as_pdf_rounded,
                    title: 'Documents',
                    subtitle: 'PDF, Word, Excel',
                    color: const Color(0xFF06B6D4),
                    onTap: _shareDocuments,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildShareCategoryCard(
                    icon: Icons.folder_zip_rounded,
                    title: 'Archives',
                    subtitle: 'ZIP, RAR, 7Z',
                    color: const Color(0xFFF59E0B),
                    onTap: _shareDocuments,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Shared Files Vault
            const Text(
              'Shared Files in this Conversation',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            if (sharedFiles.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppTheme.darkSurface
                      : AppTheme.lightSurfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? AppTheme.darkCardBorder
                        : AppTheme.lightCardBorder,
                  ),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 40,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.lightTextSecondary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No files shared yet',
                        style: TextStyle(
                          color: isDark
                              ? AppTheme.darkTextSecondary
                              : AppTheme.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...sharedFiles.map((m) {
                final iconColor = FileUtils.getFileIconColor(m.fileName);
                final icon = FileUtils.getFileIcon(m.fileName, null);

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: iconColor),
                    ),
                    title: Text(
                      m.fileName ?? 'File',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      '${FileUtils.formatBytes(m.fileSize ?? 0)} • ${m.senderEmail.split('@').first}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.open_in_new_rounded),
                      onPressed: () async {
                        if (m.fileUrl != null) {
                          final file = await StorageService().downloadFile(
                            fileUrl: m.fileUrl!,
                            fileName: m.fileName ?? 'file',
                          );
                          if (file != null) {
                            await StorageService.openFile(file.path);
                          }
                        }
                      },
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildShareCategoryCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
