import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:injectable/injectable.dart';

import '../../domain/services/car_photo_picker.dart';

@Injectable(as: CarPhotoPicker)
class ImagePickerCarPhotoPicker implements CarPhotoPicker {
  ImagePickerCarPhotoPicker();

  final ImagePicker _picker = ImagePicker();

  @override
  Future<String?> pick(PhotoSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      return file?.path;
    } catch (e) {
      // Permission refused or no camera: the form simply keeps no photo.
      debugPrint('[ImagePickerCarPhotoPicker] $e');
      return null;
    }
  }
}
