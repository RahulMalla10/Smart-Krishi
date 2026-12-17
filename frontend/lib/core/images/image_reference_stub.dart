import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

Future<String> savePickedImage(
  XFile image, {
  required String directory,
  required String fileName,
}) =>
    throw UnsupportedError('Saving images is not supported on this platform.');

Future<List<String>> saveProductImages(String productId, List<XFile> images) =>
    throw UnsupportedError('Saving images is not supported on this platform.');

ImageProvider<Object>? imageProviderForPath(String path) => null;
