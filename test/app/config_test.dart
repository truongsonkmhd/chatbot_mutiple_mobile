import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? origin(String raw, {bool debug = false}) =>
      AppConfig.tryParse(raw, allowLocalHttp: debug)?.origin.toString();

  test('nhận origin https', () {
    expect(origin('https://api.example.com'), 'https://api.example.com');
    expect(origin(' https://api.example.com/ '), 'https://api.example.com');
    expect(origin('https://api.example.com:8443'), endsWith(':8443'));
  });

  test('từ chối địa chỉ thiếu hoặc có phần thừa', () {
    for (final raw in [
      '',
      'api.example.com',
      'https://',
      'ftp://api.example.com',
      'https://api.example.com/api/v1',
      'https://api.example.com?x=1',
      'https://api.example.com#x',
      'https://ten:mat-khau@api.example.com',
    ]) {
      expect(origin(raw, debug: true), isNull, reason: raw);
    }
  });

  test('http chỉ cho máy phát triển ở bản debug', () {
    expect(origin('http://localhost:8000', debug: true), isNotNull);
    expect(origin('http://10.0.2.2:8000', debug: true), isNotNull);
    expect(origin('http://localhost:8000'), isNull);
    expect(origin('http://10.0.2.2:8000'), isNull);
    for (final host in ['api.example.com', 'localhost.example.com']) {
      expect(origin('http://$host', debug: true), isNull, reason: host);
    }
  });

  test('ghép đường dẫn API và link tệp', () {
    final config = AppConfig.tryParse('https://api.example.com')!;
    expect(
      config.api('/chats/recent', {'q': 'chị Lan'}).toString(),
      'https://api.example.com/api/v1/chats/recent?q=ch%E1%BB%8B+Lan',
    );
    expect(config.api('/users/me').hasQuery, isFalse);
    expect(
      config.resolveFile('/tep/a.jpg?sig=1').toString(),
      'https://api.example.com/tep/a.jpg?sig=1',
    );
    expect(
      config.resolveFile('https://cdn.example.com/a.jpg').host,
      'cdn.example.com',
    );
  });
}
