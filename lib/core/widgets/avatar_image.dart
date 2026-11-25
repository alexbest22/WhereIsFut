import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

class AvatarImage extends StatefulWidget {
  const AvatarImage({
    super.key,
    required this.bytes,
    this.fit = BoxFit.cover,
    this.fallbackColor = const Color(0x55ffffff),
  });
  final Uint8List? bytes;
  final BoxFit fit;
  final Color fallbackColor;
  @override
  State<AvatarImage> createState() => _AvatarImageState();
}

class _AvatarImageState extends State<AvatarImage> {
  late Future<bool> _valid = _validate();
  Future<bool> _validate() async {
    final bytes = widget.bytes;
    if (bytes == null) return false;
    try {
      // No navegador o ImageDescriptor não informa largura nem altura; a
      // conferência decodifica a foto (512 px, poucos KB).
      if (kIsWeb) {
        final codec = await ui.instantiateImageCodec(bytes);
        try {
          final frame = await codec.getNextFrame();
          try {
            return frame.image.width == 512 && frame.image.height == 512;
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          return descriptor.width == 512 && descriptor.height == 512;
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (_) {
      return false;
    }
  }

  @override
  void didUpdateWidget(covariant AvatarImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.bytes, oldWidget.bytes)) _valid = _validate();
  }

  Widget get _fallback => FittedBox(
    fit: BoxFit.contain,
    child: Icon(Icons.person_rounded, color: widget.fallbackColor, size: 120),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _valid,
    builder: (context, snapshot) =>
        widget.bytes != null &&
            snapshot.connectionState == ConnectionState.done &&
            snapshot.data == true
        ? Image.memory(
            widget.bytes!,
            fit: widget.fit,
            alignment: Alignment.topCenter,
            cacheWidth: 512,
            cacheHeight: 512,
            errorBuilder: (_, error, stack) => _fallback,
            excludeFromSemantics: true,
          )
        : _fallback,
  );
}
