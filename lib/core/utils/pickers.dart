import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../../features/cook/data/cook_api.dart';

const maxImageBytes = 8 * 1024 * 1024;
const maxPdfBytes = 15 * 1024 * 1024;

String mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.pdf')) return 'application/pdf';
  return 'image/jpeg'; // jpg, jpeg, heic converted by image_picker
}

final _imagePicker = ImagePicker();

Future<PickedUpload?> _fromXFile(XFile? f) async {
  if (f == null) return null;
  final size = await File(f.path).length();
  return PickedUpload(
    path: f.path,
    name: f.name,
    mime: mimeFor(f.name),
    size: size,
  );
}

/// Photos are re-encoded to JPEG ≤ 2048px, which keeps uploads well under 8 MB.
Future<PickedUpload?> pickImage({required bool camera}) async => _fromXFile(
  await _imagePicker.pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
  ),
);

Future<List<PickedUpload>> pickImages({int limit = 6}) async {
  final files = await _imagePicker.pickMultiImage(
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
    limit: limit < 2 ? 2 : limit,
  );
  final out = <PickedUpload>[];
  for (final f in files.take(limit)) {
    final p = await _fromXFile(f);
    if (p != null) out.add(p);
  }
  return out;
}

/// In-memory picked photo; works on web too (no file path needed).
class ReceiptFile {
  const ReceiptFile({required this.bytes, required this.name, required this.mime});
  final List<int> bytes;
  final String name;
  final String mime;
}

/// Payment receipt photo from the gallery, re-encoded like [pickImage].
Future<ReceiptFile?> pickReceiptPhoto() async {
  final f = await _imagePicker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
  );
  if (f == null) return null;
  return ReceiptFile(
    bytes: await f.readAsBytes(),
    name: f.name,
    mime: f.mimeType ?? mimeFor(f.name),
  );
}

/// PDF or image document (certificates).
Future<PickedUpload?> pickDocument() async {
  final res = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
  );
  final f = res.firstOrNull;
  if (f == null || f.path == null) return null;
  return PickedUpload(
    path: f.path!,
    name: f.name,
    mime: mimeFor(f.name),
    size: await File(f.path!).length(),
  );
}

/// Returns an i18n key when the file is too big, null when fine.
String? validateUpload(PickedUpload p) {
  if (p.isPdf && p.size > maxPdfBytes) return 'l_File_too_large';
  if (!p.isPdf && p.size > maxImageBytes) return 'l_Photo_max_8mb';
  return null;
}
