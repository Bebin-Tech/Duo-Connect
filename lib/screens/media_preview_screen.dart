import 'package:flutter/material.dart';
import '../widgets/private_image.dart';
import '../services/storage_service.dart';

class MediaPreviewScreen extends StatelessWidget {
  final String mediaUrl;
  final String title;

  const MediaPreviewScreen({
    super.key,
    required this.mediaUrl,
    this.title = 'Media Preview',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          title,
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded, color: Colors.white),
            tooltip: 'Download',
            onPressed: () async {
              final file = await StorageService().downloadFile(
                fileUrl: mediaUrl,
                fileName: title,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    file == null
                        ? 'Image could not be saved.'
                        : 'Image saved in the app download cache.',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: Hero(
            tag: 'img_preview',
            child: PrivateImage(
              imageUrl: mediaUrl,
              fit: BoxFit.contain,
              placeholder: (ctx, url) => const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
              errorWidget: (ctx, url, err) => const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white54,
                    size: 64,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Failed to load image',
                    style: TextStyle(color: Colors.white54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
