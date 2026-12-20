import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart'
    show ImageOptions, MediaOptions;
import 'package:mime/mime.dart';

import 'toast_helper.dart';

enum MediaSource { gallery, cameraPhoto, cameraVideo }

class PickedMedia {
  final String path;
  final String mimeType;

  const PickedMedia(this.path, this.mimeType);

  bool get isVideo => mimeType.startsWith('video/');
}

abstract final class MediaPickerHelper {
  static final _picker = ImagePicker();
  static final _androidPhotoPicker = ImagePickerAndroid()
    ..useAndroidPhotoPicker = true;
  static bool _picking = false;

  static Future<PickedMedia?> pick(
    BuildContext context, {
    MediaSource source = MediaSource.gallery,
    bool imagesOnly = false,
    bool preferAndroidPhotoPicker = false,
    Duration? videoLimit,
  }) async {
    if (_picking) return null;
    _picking = true;
    try {
      final file = await switch (source) {
        MediaSource.gallery
            when preferAndroidPhotoPicker &&
                !kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android =>
          _pickAndroidMedia(imagesOnly: imagesOnly),
        MediaSource.gallery when imagesOnly => _picker.pickImage(
          source: ImageSource.gallery,
        ),
        MediaSource.gallery => _picker.pickMedia(requestFullMetadata: false),
        MediaSource.cameraPhoto => _picker.pickImage(
          source: ImageSource.camera,
        ),
        MediaSource.cameraVideo => _picker.pickVideo(
          source: ImageSource.camera,
          maxDuration: videoLimit,
        ),
      };
      if (file == null || !context.mounted) return null;
      return await resolve(context, file, imagesOnly: imagesOnly);
    } on Exception {
      // Picker cancellation returns null above. Only failures reach the toast.
    } finally {
      _picking = false;
    }
    if (context.mounted) {
      ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
    }
    return null;
  }

  static Future<XFile?> _pickAndroidMedia({required bool imagesOnly}) async {
    if (imagesOnly) {
      return _androidPhotoPicker.getImageFromSource(
        source: ImageSource.gallery,
      );
    }
    final files = await _androidPhotoPicker.getMedia(
      options: const MediaOptions(
        imageOptions: ImageOptions(requestFullMetadata: false),
        allowMultiple: false,
      ),
    );
    return files.firstOrNull;
  }

  static Future<PickedMedia?> resolve(
    BuildContext context,
    XFile file, {
    bool imagesOnly = false,
  }) async {
    try {
      // Read only the file signature, even for large videos.
      final header = await file
          .openRead(0, 32)
          .expand((bytes) => bytes)
          .toList();
      final type =
          lookupMimeType(file.path, headerBytes: header) ?? file.mimeType;
      if (type != null &&
          (type.startsWith('image/') ||
              (!imagesOnly && type.startsWith('video/')))) {
        return PickedMedia(file.path, type);
      }
    } on Exception {
      // An unreadable capture is handled like an unsupported format.
    }
    if (context.mounted) {
      ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
    }
    return null;
  }
}
