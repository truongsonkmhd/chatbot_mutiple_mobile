import 'dart:io';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/data/document_format.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const mb = 1024 * 1024;
final pdf = Uint8List.fromList('%PDF-1.7 abc'.codeUnits);
final ole = Uint8List.fromList([
  0xd0,
  0xcf,
  0x11,
  0xe0,
  0xa1,
  0xb1,
  0x1a,
  0xe1,
]);
final zip = Uint8List.fromList([0x50, 0x4b, 3, 4, 9]);
final text = Uint8List.fromList('a,b\n1,2'.codeUnits);

final class TestFile extends Fake implements XFile {
  TestFile(this.name, this.bytes, {int? length, this.error})
    : _length = length ?? bytes.length;

  @override
  final String name;
  final Uint8List bytes;
  final int _length;
  final Object? error;
  bool wasRead = false;

  @override
  String get path => name;
  @override
  Future<int> length() async => _length;
  @override
  Future<Uint8List> readAsBytes() async {
    wasRead = true;
    if (error case final error?) throw error;
    return bytes;
  }
}

void main() {
  Future<PickedFiles> pick(List<XFile> files, {int limit = 3}) =>
      DeviceImageLibrary(null, () async => files).pickFiles(limit: limit);

  test('đủ 7 loại, loại gửi đi suy từ đuôi', () async {
    final cases = {
      'a.pdf': (pdf, 'application/pdf'),
      'b.doc': (ole, 'application/msword'),
      'c.DOCX': (
        zip,
        'application/vnd.openxmlformats-officedocument.wordprocessingml'
            '.document',
      ),
      'd.xls': (ole, 'application/vnd.ms-excel'),
      'e.xlsx': (
        zip,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ),
      'f.txt': (text, 'text/plain'),
      'g.Csv': (text, 'text/csv'),
    };
    for (final MapEntry(key: name, value: (bytes, type)) in cases.entries) {
      final picked = await pick([TestFile(name, bytes)]);
      expect(picked.rejected, isEmpty, reason: name);
      expect(picked.files.single.contentType, type);
      expect(picked.files.single.filename, name.toLowerCase());
      expect(picked.files.single.bytes, bytes);
      expect(picked.files.single.isImage, isFalse);
    }
  });

  test('tệp sai nêu tên và lý do, tệp đúng cùng lượt vẫn giữ', () async {
    final huge = TestFile('nang.pdf', pdf, length: 10 * mb + 1);
    final wrong = TestFile('anh.jpg', pdf);
    final picked = await pick([
      TestFile('tot.pdf', pdf),
      wrong,
      TestFile('khong-duoi', pdf),
      huge,
      TestFile('rong.txt', Uint8List(0)),
      TestFile('gia.pdf', zip),
      TestFile('gia.docx', ole),
      TestFile('cut.xls', Uint8List.sublistView(ole, 0, 7)),
      TestFile('hong.csv', text, error: const FileSystemException()),
      TestFile('tot.csv', text),
    ]);
    expect([for (final f in picked.files) f.filename], ['tot.pdf', 'tot.csv']);
    expect(picked.rejected, [
      (name: 'anh.jpg', problem: FileProblem.wrongType),
      (name: 'khong-duoi', problem: FileProblem.wrongType),
      (name: 'nang.pdf', problem: FileProblem.tooLarge),
      (name: 'rong.txt', problem: FileProblem.empty),
      (name: 'gia.pdf', problem: FileProblem.unreadable),
      (name: 'gia.docx', problem: FileProblem.unreadable),
      (name: 'cut.xls', problem: FileProblem.unreadable),
      (name: 'hong.csv', problem: FileProblem.unreadable),
    ]);
    expect(huge.wasRead, isFalse);
    expect(wrong.wasRead, isFalse);
  });

  test('vừa đúng 10 MB thì nhận', () async {
    final bytes = Uint8List(10 * mb)..setAll(0, pdf);
    expect((await pick([TestFile('a.pdf', bytes)])).files, hasLength(1));
  });

  test('quá số còn thiếu: giữ các tệp đầu, không đọc phần dư', () async {
    final extra = TestFile('3.pdf', pdf);
    final picked = await pick([
      TestFile('1.pdf', pdf),
      TestFile('2.pdf', pdf),
      extra,
      TestFile('4.exe', pdf),
    ], limit: 2);
    expect([for (final f in picked.files) f.filename], ['1.pdf', '2.pdf']);
    expect(picked.rejected, [
      (name: '3.pdf', problem: FileProblem.overLimit),
      (name: '4.exe', problem: FileProblem.wrongType),
    ]);
    expect(extra.wasRead, isFalse);
    expect((await pick([extra], limit: 0)).files, isEmpty);
    expect((await pick([])).rejected, isEmpty);
  });

  test('làm sạch tên', () {
    const format = DocumentFormat.pdf;
    for (final (raw, clean) in [
      ('Báo giá (bản 2).PDF', 'Báo giá (bản 2).pdf'),
      ('../..\\etc/a.pdf', '....etca.pdf'),
      ('a\u0000b\nc\u007f\u0085.pdf', 'abc.pdf'),
      // Đảo chiều chữ để giấu đuôi thật.
      ('hoa-don\u202efdp.pdf', 'hoa-donfdp.pdf'),
      ('  .pdf', 'tep.pdf'),
      ('/.pdf', 'tep.pdf'),
      ('v1.2.pdf', 'v1.2.pdf'),
    ]) {
      expect(format.safeName(raw), clean);
    }
    for (final letter in ['a', 'ế', '😀']) {
      final name = format.safeName('${letter * 300}.pdf');
      expect(name.runes, hasLength(120));
      expect(name, endsWith('$letter.pdf'));
    }
    expect(format.safeName('${'a' * 116}.pdf').length, 120);
  });

  group('bản sao tạm', () {
    const id = '0f0e0d0c-0b0a-3908-8706-050403020100';
    const other = '1f0e0d0c-0b0a-3908-8706-050403020100';
    late Directory app;
    setUp(() => app = Directory.systemTemp.createTempSync('f008'));
    tearDown(() => app.deleteSync(recursive: true));

    XFile write(String path, [List<int>? bytes]) => XFile(
      (File('${app.path}/$path')
            ..createSync(recursive: true)
            ..writeAsBytesSync(bytes ?? pdf))
          .path
          .replaceAll('/', Platform.pathSeparator),
    );
    bool exists(String path) =>
        FileSystemEntity.typeSync('${app.path}/$path') !=
        FileSystemEntityType.notFound;

    Future<PickedFiles> pickIn(
      String temporary,
      Future<List<XFile>> Function() open,
    ) {
      Directory('${app.path}/$temporary').createSync(recursive: true);
      return IOOverrides.runZoned(
        () => DeviceImageLibrary(null, open).pickFiles(limit: 1),
        getSystemTempDirectory: () => Directory('${app.path}/$temporary'),
      );
    }

    test('Android: xóa cả tệp được nhận, bị loại và dư', () async {
      write('cache/khac/giu.pdf');
      final picked = await pickIn(
        'code_cache',
        () async => [
          write('cache/$id/a.pdf'),
          write('cache/$other/b.zip'),
          write('cache/$other/c.pdf'),
        ],
      );
      expect(picked.files.single.filename, 'a.pdf');
      expect(picked.files.single.bytes, pdf);
      expect(picked.rejected, hasLength(2));
      expect(exists('cache/$id'), isFalse);
      expect(exists('cache/$other'), isFalse);
      expect(exists('cache/khac/giu.pdf'), isTrue);
    });

    test('Android: thư mục của tệp đó còn từ lượt trước vẫn xóa tệp', () async {
      write('cache/$id/a.pdf');
      await pickIn('code_cache', () async => [write('cache/$id/a.pdf')]);
      expect(exists('cache/$id/a.pdf'), isFalse);
    });

    test('Android: cả lượt hỏng thì dọn bản đã chép và báo rõ', () async {
      Directory('${app.path}/cache').createSync();
      await expectLater(
        pickIn('code_cache', () async {
          write('cache/$id/a.pdf');
          throw PlatformException(
            code: 'Exception',
            message: 'java.lang.Exception: Failed to read file: content://x',
          );
        }),
        throwsA(
          isA<ImagePickException>().having(
            (e) => e.error,
            'lỗi',
            ImagePickError.unreadable,
          ),
        ),
      );
      expect(exists('cache/$id'), isFalse);
    });

    test('iOS: xóa bản sao trong thư mục tạm', () async {
      final picked = await pickIn(
        'tmp',
        () async => [write('tmp/app-Inbox/a.pdf')],
      );
      expect(picked.files, hasLength(1));
      expect(exists('tmp/app-Inbox/a.pdf'), isFalse);
    });

    test('tệp gốc ngoài thư mục tạm: không bao giờ xóa', () async {
      for (final temporary in ['code_cache', 'tmp']) {
        final picked = await pickIn(
          temporary,
          () async => [write('Documents/goc.pdf'), write('Documents/goc.zip')],
        );
        expect(picked.files, hasLength(1));
        expect(exists('Documents/goc.pdf'), isTrue);
        expect(exists('Documents/goc.zip'), isTrue);
      }
    });
  });

  test('không mở được trình chọn tệp', () async {
    for (final error in [
      PlatformException(code: 'ActivityNotFoundException'),
      MissingPluginException(),
      StateError('lạ'),
    ]) {
      await expectLater(
        DeviceImageLibrary(null, () async => throw error).pickFiles(limit: 1),
        throwsA(
          isA<ImagePickException>().having(
            (e) => e.error,
            'lỗi',
            ImagePickError.unavailable,
          ),
        ),
      );
    }
  });

  test('ảnh vẫn giới hạn 5 MB, tệp 10 MB, 3 mục', () {
    expect(OutgoingAttachment.maxImageBytes, 5 * mb);
    expect(OutgoingAttachment.maxFileBytes, 10 * mb);
    expect(OutgoingAttachment.maxPerMessage, 3);
  });
}
