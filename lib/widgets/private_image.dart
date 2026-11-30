import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/storage_service.dart';

/// New encrypted media is fetched through authenticated Storage and decrypted locally.
/// Legacy HTTPS images remain readable.
class PrivateImage extends StatefulWidget {
  final String imageUrl;
  final BoxFit? fit;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;
  const PrivateImage({
    super.key,
    required this.imageUrl,
    this.fit,
    this.placeholder,
    this.errorWidget,
  });
  @override
  State<PrivateImage> createState() => _PrivateImageState();
}

class _PrivateImageState extends State<PrivateImage> {
  Future<File?>? _file;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PrivateImage old) {
    super.didUpdateWidget(old);
    if (old.imageUrl != widget.imageUrl) _load();
  }

  void _load() {
    _file = widget.imageUrl.startsWith('dcenc:')
        ? StorageService().downloadFile(
            fileUrl: widget.imageUrl,
            fileName: widget.imageUrl.split('/').last,
          )
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (_file == null) {
      return CachedNetworkImage(
        imageUrl: widget.imageUrl,
        fit: widget.fit,
        placeholder: widget.placeholder,
        errorWidget: (c, u, e) =>
            widget.errorWidget?.call(c, u, e) ?? const Icon(Icons.broken_image),
      );
    }
    return FutureBuilder<File?>(
      future: _file,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.placeholder?.call(context, widget.imageUrl) ??
              const CircularProgressIndicator();
        }
        if (snapshot.data == null) {
          return widget.errorWidget?.call(
                context,
                widget.imageUrl,
                snapshot.error ?? 'Image unavailable',
              ) ??
              const Icon(Icons.broken_image);
        }
        return Image.file(snapshot.data!, fit: widget.fit);
      },
    );
  }
}
