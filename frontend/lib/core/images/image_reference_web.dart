import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

Future<String> savePickedImage(
  XFile image, {
  required String directory,
  required String fileName,
}) async {
  final bytes = await image.readAsBytes();
  final mimeType = image.mimeType ?? 'image/jpeg';
  return 'data:$mimeType;base64,${base64Encode(bytes)}';
}

Future<List<String>> saveProductImages(String productId, List<XFile> images) async {
  return Future.wait(images.map((image) async {
    final bytes = await image.readAsBytes();
    final mimeType = image.mimeType ?? 'image/jpeg';
    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }));
}

ImageProvider<Object>? imageProviderForPath(String path) =>
    path.startsWith('http') || path.startsWith('blob:')
        ? NetworkImage(path)
        : null;
