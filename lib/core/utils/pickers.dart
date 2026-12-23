import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../../features/cook/data/cook_api.dart';

const maxImageBytes = 8 * 1024 * 1024;
const maxPdfBytes = 15 * 1024 * 1024;

/// The server takes payment receipts (photo or PDF) up to this size.
const maxReceiptBytes = 8 * 1024 * 1024;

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

/// In-memory picked receipt (photo or PDF); works on web too (no file path needed).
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

/// The picked receipt cannot be sent; [messageKey] is an i18n key.
class ReceiptPickException implements Exception {
  const ReceiptPickException(this.messageKey);
  final String messageKey;
}

/// Payment receipt saved as a PDF (Kaspi "Share" → file). Throws
/// [ReceiptPickException] when the file is too big or is not a PDF.
Future<ReceiptFile?> pickReceiptPdf() async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (f == null) return null;
  // Checked before reading, so a huge file never gets loaded into memory.
  if ((await f.length() ?? 0) > maxReceiptBytes) {
    throw const ReceiptPickException('l_Receipt_max_8mb');
  }
  final bytes = await f.readAsBytes();
  if (!isPdfBytes(bytes)) {
    throw const ReceiptPickException('l_Receipt_not_pdf');
  }
  // Some Android file providers drop the extension, so the type is not taken
  // from the name.
  return ReceiptFile(bytes: bytes, name: f.name, mime: 'application/pdf');
}

/// Whether the content is a PDF: "%PDF-" within the first 1024 bytes, which is
/// how PDF readers look for it.
bool isPdfBytes(List<int> bytes) =>
    String.fromCharCodes(bytes.take(1024)).contains('%PDF-');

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
