import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String> savePickedImage(
  XFile image, {
  required String directory,
  required String fileName,
}) async {
  final root = await getApplicationSupportDirectory();
  final folder = Directory(p.join(root.path, directory));
  await folder.create(recursive: true);
  final extension = p.extension(image.path);
  final savedImage = File(p.join(folder.path, '$fileName$extension'));
  await savedImage.writeAsBytes(await image.readAsBytes(), flush: true);
  return savedImage.path;
}

Future<List<String>> saveProductImages(String productId, List<XFile> images) async {
  final root = await getApplicationDocumentsDirectory();
  final folder = Directory(p.join(root.path, 'product_images', productId));
  await folder.create(recursive: true);

  final paths = <String>[];
  for (var i = 0; i < images.length; i++) {
    final extension = p.extension(images[i].path);
    final file = File(p.join(folder.path, '$i$extension'));
    await file.writeAsBytes(await images[i].readAsBytes(), flush: true);
    paths.add(file.path);
  }
  return paths;
}

ImageProvider<Object>? imageProviderForPath(String path) {
  final file = File(path);
  return file.existsSync() ? FileImage(file) : null;
}
