import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:taptamaq/core/utils/pickers.dart';
import 'package:taptamaq/features/orders/data/orders.dart';
import 'package:taptamaq/features/orders/presentation/orders_screen.dart';

import 'helpers.dart';

final class _FakeFile extends PlatformFile {
  _FakeFile(this.name, this._bytes, {this.size});

  @override
  final String name;
  final Uint8List _bytes;
  final int? size;
  bool wasRead = false;

  @override
  Uri get uri => Uri.parse('content://files/$name');
  @override
  XFile get xFile => XFile.fromData(_bytes, name: name);
  @override
  int? lengthSync() => size ?? _bytes.length;
  @override
  Future<int?> length() async => lengthSync();
  @override
  Future<Uint8List> readAsBytes() async {
    wasRead = true;
    return _bytes;
  }

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

class _FakeFilePicker extends FilePickerPlatform {
  _FakeFilePicker(this.file);
  final PlatformFile? file;
  List<String>? extensions;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    extensions = allowedExtensions;
    return file;
  }
}

class _FakeOrders implements OrdersRepository {
  final uploads = <(String, ReceiptFile)>[];

  @override
  Future<void> uploadReceipt(String id, ReceiptFile file) async =>
      uploads.add((id, file));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

Future<_FakeOrders> _pickPdf(WidgetTester t, _FakeFilePicker picker) async {
  FilePickerPlatform.instance = picker;
  final repo = _FakeOrders();
  final order = Order.fromJson({
    'id': 'o1',
    'status': 'AWAITING_PAYMENT',
    'paymentStatus': 'PENDING',
    'totalAmount': 4500,
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'items': <Object?>[],
  });
  await pump(t, const OrdersScreen(), [
    myOrdersProvider.overrideWith((ref) async => [order]),
    ordersRepositoryProvider.overrideWithValue(repo),
  ]);
  await t.ensureVisible(find.text('Чекті тіркеу'));
  await t.pumpAndSettle();
  await t.tap(find.text('Чекті тіркеу'));
  await t.pumpAndSettle();
  expect(find.text('Галереядан фото'), findsOneWidget);
  await t.tap(find.text('PDF файл'));
  await t.pumpAndSettle();
  return repo;
}

void main() {
  late FilePickerPlatform original;
  setUp(() => original = FilePickerPlatform.instance);
  tearDown(() => FilePickerPlatform.instance = original);

  testWidgets('a PDF receipt is uploaded as application/pdf', (t) async {
    // No extension: some Android file providers return such names.
    final picker = _FakeFilePicker(_FakeFile('receipt', _bytes('%PDF-1.4 x')));
    final repo = await _pickPdf(t, picker);
    expect(picker.extensions, ['pdf']);
    final (id, file) = repo.uploads.single;
    expect(id, 'o1');
    expect(file.mime, 'application/pdf');
    expect(utf8.decode(file.bytes), '%PDF-1.4 x');
    expect(
      find.text('Чек жіберілді. Төлемнің расталуын күтіңіз.'),
      findsOneWidget,
    );
  });

  testWidgets('a file that is not a PDF is refused', (t) async {
    final file = _FakeFile('receipt.pdf', _bytes('not a pdf'));
    final repo = await _pickPdf(t, _FakeFilePicker(file));
    expect(repo.uploads, isEmpty);
    expect(find.textContaining('Бұл PDF файл емес'), findsOneWidget);
  });

  testWidgets('a PDF over 8 MB is refused without reading it', (t) async {
    final file = _FakeFile(
      'receipt.pdf',
      _bytes('%PDF-1.4'),
      size: maxReceiptBytes + 1,
    );
    final repo = await _pickPdf(t, _FakeFilePicker(file));
    expect(repo.uploads, isEmpty);
    expect(file.wasRead, isFalse);
    expect(find.text('Чек өлшемі 8 МБ-тан аспауы керек.'), findsOneWidget);
  });

  testWidgets('closing the file picker sends nothing', (t) async {
    final repo = await _pickPdf(t, _FakeFilePicker(null));
    expect(repo.uploads, isEmpty);
    expect(find.text('Чекті тіркеу'), findsOneWidget);
  });
}
