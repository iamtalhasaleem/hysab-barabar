import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Lets the user pick an image and copies it into the app's private storage so
/// it survives the original being deleted. Returns the stored path or null.
Future<String?> pickAndStoreImage({
  required String folder,
  ImageSource source = ImageSource.gallery,
  double maxSize = 512,
}) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: maxSize,
      maxHeight: maxSize,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, folder));
    await dir.create(recursive: true);
    final dest = p.join(dir.path, '${DateTime.now().microsecondsSinceEpoch}${p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path)}');
    await File(picked.path).copy(dest);
    return dest;
  } catch (_) {
    return null;
  }
}
