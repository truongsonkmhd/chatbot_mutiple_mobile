import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('chatbotmulti/documents');
const _max = OutgoingAttachment.maxFileBytes;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final pdf = Uint8List.fromList('%PDF-1.7 abc'.codeUnits);
  final read = <String>[];

  void phone(List<Map<String, Object?>> files, Map<String, Uint8List> bytes) {
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'open') {
        expect(call.arguments, contains('application/pdf'));
        return files;
      }
      final arguments = call.arguments as Map<Object?, Object?>;
      final uri = arguments['uri']! as String;
      expect(arguments['limit'], _max + 1);
      read.add(uri);
      return bytes[uri] ?? (throw PlatformException(code: 'unreadable'));
    });
  }

  setUp(() {
    read.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(_channel, null);
  });

  test('tệp quá lớn không bị đọc, tệp hỏng không làm mất tệp khác', () async {
    phone(
      [
        {'uri': 'c://1', 'name': 'nang.pdf', 'size': 3000000000},
        {'uri': 'c://2', 'name': 'mat.pdf', 'size': 12},
        {'uri': 'c://3', 'name': 'Báo giá.pdf', 'size': 12},
        {'uri': 'c://4', 'name': 'khong-khai.pdf', 'size': null},
        {'uri': 'c://5', 'name': 'khai-sai.pdf', 'size': 0},
        {'uri': 'c://6', 'name': 'rong.txt', 'size': 0},
      ],
      {
        'c://3': pdf,
        'c://4': pdf,
        'c://5': Uint8List(_max + 1)..setAll(0, pdf),
        'c://6': Uint8List(0),
      },
    );
    final picked = await const DeviceImageLibrary().pickFiles(limit: 3);
    expect(
      [for (final file in picked.files) file.filename],
      ['Báo giá.pdf', 'khong-khai.pdf'],
    );
    expect(picked.rejected, [
      (name: 'nang.pdf', problem: FileProblem.tooLarge),
      (name: 'mat.pdf', problem: FileProblem.unreadable),
      (name: 'khai-sai.pdf', problem: FileProblem.tooLarge),
      (name: 'rong.txt', problem: FileProblem.empty),
    ]);
    expect(read, isNot(contains('c://1')));
  });

  test('bỏ qua thì rỗng, không có trình chọn thì báo', () async {
    phone([], {});
    expect((await const DeviceImageLibrary().pickFiles(limit: 1)).files, []);
    messenger.setMockMethodCallHandler(
      _channel,
      (_) async => throw PlatformException(code: 'unavailable'),
    );
    await expectLater(
      const DeviceImageLibrary().pickFiles(limit: 1),
      throwsA(isA<ImagePickException>()),
    );
  });
}
