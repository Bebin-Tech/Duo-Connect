import 'dart:io';
import 'package:flutter/material.dart';
import '../core/utils/file_utils.dart';
import '../services/storage_service.dart';

class FileMessageCard extends StatefulWidget {
  final String fileName;
  final int? fileSize;
  final String fileUrl;
  final bool isSender;

  const FileMessageCard({
    super.key,
    required this.fileName,
    this.fileSize,
    required this.fileUrl,
    required this.isSender,
  });

  @override
  State<FileMessageCard> createState() => _FileMessageCardState();
}

class _FileMessageCardState extends State<FileMessageCard> {
  final StorageService _storageService = StorageService();
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  File? _downloadedFile;

  @override
  void initState() {
    super.initState();
    _checkIfDownloaded();
  }

  Future<void> _checkIfDownloaded() async {
    // Check if file exists in cache
    final localFile = await _storageService.getCachedFile(
      fileUrl: widget.fileUrl,
      fileName: widget.fileName,
    );
    if (mounted && localFile != null) {
      setState(() {
        _downloadedFile = localFile;
      });
    }
  }

  Future<void> _handleAction() async {
    if (_downloadedFile != null && await _downloadedFile!.exists()) {
      await StorageService.openFile(_downloadedFile!.path);
    } else {
      setState(() {
        _isDownloading = true;
        _downloadProgress = 0.0;
      });

      final file = await _storageService.downloadFile(
        fileUrl: widget.fileUrl,
        fileName: widget.fileName,
        onProgress: (p) {
          if (mounted) {
            setState(() {
              _downloadProgress = p;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadedFile = file;
        });

        if (file != null) {
          await StorageService.openFile(file.path);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = widget.isSender
        ? Colors.white
        : Theme.of(context).textTheme.bodyMedium?.color;
    final subColor = widget.isSender ? Colors.white70 : Colors.grey;
    final iconColor = FileUtils.getFileIconColor(widget.fileName);
    final iconData = FileUtils.getFileIcon(widget.fileName, null);

    return InkWell(
      onTap: _handleAction,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: widget.isSender
              ? Colors.white.withValues(alpha: 0.12)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: widget.isSender
                ? Colors.white24
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(iconData, color: iconColor, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        FileUtils.formatBytes(widget.fileSize ?? 0),
                        style: TextStyle(color: subColor, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_isDownloading)
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      value: _downloadProgress > 0 ? _downloadProgress : null,
                      strokeWidth: 2.5,
                      color: widget.isSender
                          ? Colors.white
                          : Theme.of(context).primaryColor,
                    ),
                  )
                else
                  Icon(
                    _downloadedFile != null
                        ? Icons.folder_open_rounded
                        : Icons.download_rounded,
                    color: widget.isSender
                        ? Colors.white
                        : Theme.of(context).primaryColor,
                    size: 24,
                  ),
              ],
            ),
            if (_isDownloading && _downloadProgress > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _downloadProgress,
                  minHeight: 3,
                  backgroundColor: subColor.withValues(alpha: 0.3),
                  valueColor: AlwaysStoppedAnimation(
                    widget.isSender
                        ? Colors.white
                        : Theme.of(context).primaryColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
