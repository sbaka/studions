import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;

/// Service for handling image operations in chat
class ChatImageService {
  final ImagePicker _imagePicker = ImagePicker();

  /// Pick an image from gallery
  Future<({Uint8List bytes, String fileName})?> pickFromGallery() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );

    if (image == null) return null;

    return _processImage(image);
  }

  /// Pick an image from camera
  Future<({Uint8List bytes, String fileName})?> pickFromCamera() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );

    if (image == null) return null;

    return _processImage(image);
  }

  /// Process and convert image if needed
  Future<({Uint8List bytes, String fileName})> _processImage(
      XFile image) async {
    var bytes = await image.readAsBytes();
    var fileName = image.name;

    // Check if it's a HEIC file and convert it
    final extension = path.extension(fileName).toLowerCase();
    if (extension == '.heic' || extension == '.heif') {
      // Compress and convert HEIC to JPG using flutter_image_compress
      final compressedBytes = await FlutterImageCompress.compressWithFile(
        image.path,
        format: CompressFormat.jpeg,
        quality: 85,
      );

      if (compressedBytes != null) {
        bytes = compressedBytes;
        fileName = fileName.replaceAll(
            RegExp(r'\.(heic|heif)$', caseSensitive: false), '.jpg');
      }
    }

    return (bytes: bytes, fileName: fileName);
  }
}
