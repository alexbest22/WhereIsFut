import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/config/cloud_config.dart';
import '../../../core/config/emulator_config.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/avatar.dart';
import '../presentation/avatar_crop_screen.dart';

enum AvatarSource { camera, gallery }

abstract interface class AvatarPicker {
  /// [context] abre o recorte em Flutter na web, onde não há editor nativo.
  Future<Uint8List?> pick(
    BuildContext context,
    String uid,
    AvatarSource source,
  );
  Future<Uint8List?> recover(String uid);
}

final avatarPickerProvider = Provider<AvatarPicker>(
  (ref) => NativeAvatarPicker(),
);

final class NativeAvatarPicker implements AvatarPicker {
  final _picker = ImagePicker();
  String get _project =>
      CloudConfig.enabled ? CloudConfig.projectId : EmulatorConfig.projectId;
  Future<File> _pending() async => File(
    '${(await getApplicationSupportDirectory()).path}/avatar-pending.json',
  );
  // O Android pode encerrar o app durante a galeria/recorte; o marcador
  // permite recuperar a foto. O navegador não tem pasta do app nem esse
  // reinício, então a web não grava marcador.
  bool get _recoverable => !kIsWeb && Platform.isAndroid;
  Future<void> _clear() async {
    if (!_recoverable) return;
    final file = await _pending();
    if (await file.exists()) await file.delete();
  }

  @override
  Future<Uint8List?> pick(
    BuildContext context,
    String uid,
    AvatarSource source,
  ) async {
    if (_recoverable) {
      await (await _pending()).writeAsString(
        jsonEncode({'uid': uid, 'project': _project}),
      );
    }
    try {
      final image = await _picker.pickImage(
        source: source == AvatarSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        requestFullMetadata: false,
      );
      if (image == null) return null;
      if (kIsWeb) {
        final bytes = await image.readAsBytes();
        if (!context.mounted) return null;
        final png = await AvatarCropScreen.open(context, bytes);
        return png == null ? null : await normalize(png);
      }
      return await _crop(image.path);
    } finally {
      await _clear();
    }
  }

  @override
  Future<Uint8List?> recover(String uid) async {
    if (!_recoverable) return null;
    final pending = await _pending();
    if (!await pending.exists()) return null;
    try {
      final context = jsonDecode(await pending.readAsString()) as Map;
      final cropped = await ImageCropper().recoverImage();
      final lost = await _picker.retrieveLostData();
      // Uma foto pendente nunca é aplicada a outra conta ou ambiente.
      if (context['uid'] != uid || context['project'] != _project) return null;
      if (cropped != null) return await normalize(await cropped.readAsBytes());
      if (lost.exception != null) throw lost.exception!;
      final files = lost.files;
      if (files == null || files.isEmpty) return null;
      return await _crop(files.first.path);
    } on MissingPluginException {
      return null;
    } finally {
      await _clear();
    }
  }

  Future<Uint8List?> _crop(String source) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: source,
      maxWidth: 512,
      maxHeight: 512,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      compressQuality: 100,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Ajustar foto',
          toolbarColor: AppColors.background,
          toolbarWidgetColor: AppColors.text,
          activeControlsWidgetColor: AppColors.primary,
          lockAspectRatio: true,
          initAspectRatio: CropAspectRatioPreset.square,
        ),
        IOSUiSettings(title: 'Ajustar foto', aspectRatioLockEnabled: true),
      ],
    );
    if (cropped == null) return null;
    return normalize(await cropped.readAsBytes());
  }

  // Normaliza dimensões, remove EXIF e reduz qualidade somente quando necessário.
  static Future<Uint8List> normalize(Uint8List source) async {
    if (source.length > 32 * 1024 * 1024) {
      throw const FormatException('Escolha uma foto menor.');
    }
    final codec = await ui.instantiateImageCodec(
      source,
      targetWidth: 512,
      targetHeight: 512,
      allowUpscaling: true,
    );
    Uint8List png;
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const FormatException('Não foi possível processar a foto.');
        }
        png = data.buffer.asUint8List();
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
    for (final quality in [80, 70, 60, 50, 40, 30, 20, 10]) {
      final jpeg = await FlutterImageCompress.compressWithList(
        png,
        minWidth: 512,
        minHeight: 512,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (jpeg.length <= AvatarLimits.maxBytes) {
        AvatarLimits.validate(jpeg);
        return jpeg;
      }
    }
    throw const FormatException(
      'Não foi possível reduzir a foto. Escolha outra imagem.',
    );
  }
}
