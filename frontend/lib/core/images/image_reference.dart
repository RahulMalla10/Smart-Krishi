import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'image_reference_stub.dart'
    if (dart.library.io) 'image_reference_native.dart'
    if (dart.library.js_interop) 'image_reference_web.dart'
    as implementation;

Future<String> savePickedImage(
  XFile image, {
  required String directory,
  required String fileName,
}) =>
    implementation.savePickedImage(
      image,
      directory: directory,
      fileName: fileName,
    );

Future<List<String>> saveProductImages(String productId, List<XFile> images) =>
    implementation.saveProductImages(productId, images);

ImageProvider<Object>? imageProviderForPath(String path) {
  if (path.startsWith('data:')) {
    final data = UriData.fromUri(Uri.parse(path));
    return MemoryImage(Uint8List.fromList(data.contentAsBytes()));
  }
  return implementation.imageProviderForPath(path);
}
