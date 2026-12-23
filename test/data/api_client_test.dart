import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_client.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_clock.dart';
import '../support/fixtures.dart';
import 'fake_server.dart';

const path = '/viec';
const fullPath = '/api/v1/viec';

void main() {
  late Harness h;

  setUp(() async {
    h = Harness();
    await h.signIn();
  });

  Future<Object?> failureOf(Future<Object?> call) async {
    try {
      await call;
    } catch (error) {
      return error;
    }
    return null;
  }

  test('GET: query, Bearer, không cookie, JSON UTF-8', () async {
    h.on(fullPath, (_) => reply(200, '{"ten":"Chị Lan"}'));
    expect(await h.api.get(path, query: {'q': 'chị Lan'}), {'ten': 'Chị Lan'});

    final request = h.requests.single;
    expect(request.method, 'GET');
    expect(request.url.queryParameters, {'q': 'chị Lan'});
    expect(bearer(request), 'Bearer access-1');
    expect(request.headers.keys, isNot(contains('Cookie')));
    expect(request.followRedirects, isFalse);
  });

  test('POST JSON và form', () async {
    h.on(fullPath, (_) => reply(200));
    expect(await h.api.post(path, json: {'message': 'Chào'}), isNull);
    expect(h.requests.last.headers['Content-Type'], 'application/json');
    expect(jsonDecode(utf8.decode(h.requests.last.bodyBytes)), {
      'message': 'Chào',
    });

    await h.api.post(path, form: {'a': '1&2'});
    expect(h.requests.last.bodyFields, {'a': '1&2'});

    await h.api.post(path);
    expect(h.requests.last.bodyBytes, isEmpty);
  });

  test('cookie server đặt không được gửi lại', () async {
    h.on(
      fullPath,
      (_) => reply(200, '{}', {'set-cookie': 'access_token=cu; Path=/'}),
    );
    await h.api.get(path);
    await h.api.get(path);
    expect(h.requests.last.headers.keys, isNot(contains('Cookie')));
  });

  test('mã lỗi thành AppFailure kèm detail', () async {
    final expected = <int, Matcher>{
      400: isA<BadRequestFailure>(),
      403: isA<ForbiddenFailure>(),
      404: isA<NotFoundFailure>(),
      409: isA<ConflictFailure>(),
      422: isA<ValidationFailure>(),
      429: isA<RateLimitedFailure>(),
    };
    for (final MapEntry(key: status, value: matcher) in expected.entries) {
      h.on(fullPath, (_) => reply(status, errorJson('Lý do')));
      final failure = await failureOf(h.api.get(path));
      expect(failure, matcher);
      expect((failure! as RejectedFailure).detail, 'Lý do');
    }
    for (final status in [500, 502, 503]) {
      h.on(fullPath, (_) => reply(status, '<html>'));
      expect(
        await failureOf(h.api.get(path)),
        isA<ServerFailure>().having((f) => f.statusCode, 'mã', status),
      );
    }
  });

  test('detail dạng mảng, thiếu hoặc hỏng', () async {
    Future<String?> detail(String body) async {
      h.on(fullPath, (_) => reply(422, body));
      return (await failureOf(h.api.get(path)) as ValidationFailure).detail;
    }

    expect(await detail(validationErrorJson), 'Field required');
    expect(await detail('{"detail":[{"msg":"a"},3,{"msg":"b"}]}'), 'a\nb');
    for (final body in ['', '<html>', '[]', '{}', '{"detail":" "}']) {
      expect(await detail(body), isNull, reason: body);
    }
    expect(await detail('{"detail":[]}'), isNull);
    expect(await detail('{"detail":{"a":1}}'), isNull);
  });

  test('chuyển hướng, mã lạ, JSON hỏng', () async {
    for (final response in [
      reply(302, '', {'location': 'https://khac.example.com/'}),
      reply(418),
      reply(200, '{"a":'),
      http.Response.bytes([0xff, 0xfe], 200),
    ]) {
      h.on(fullPath, (_) => response);
      expect(
        await failureOf(h.api.get(path)),
        isA<UnexpectedResponseFailure>(),
      );
    }
    expect(h.requests, hasLength(4), reason: 'không đi theo chuyển hướng');
  });

  test('mất mạng', () async {
    expect(await failureOf(h.api.get(path)), isA<NetworkFailure>());
  });

  test('mỗi thao tác một thời hạn, xong thì không còn hẹn giờ', () async {
    final pending = Completer<http.Response>();
    h.on(fullPath, (_) => pending.future);
    final get = failureOf(h.api.get(path));
    final send = failureOf(
      h.api.post(path, timeout: ApiClient.customerSendTimeout),
    );
    await pumpEventQueue();
    expect(h.clock.activeTimers, 2);
    await h.clock.elapse(const Duration(seconds: 15));
    expect(await get, isA<TimeoutFailure>());
    expect(h.clock.activeTimers, 1);
    await h.clock.elapse(const Duration(seconds: 45));
    expect(await send, isA<TimeoutFailure>());

    h.on(fullPath, (_) => reply(200, '{}'));
    await h.api.get(path);
    expect(h.clock.activeTimers, 0);
  });

  test('quá giờ thì hủy request, kể cả khi đang tải thân', () async {
    final clock = FakeClock();
    final body = StreamController<List<int>>();
    addTearDown(body.close);
    var aborted = false;
    final transport = ApiTransport(
      config: AppConfig.tryParse('https://api.example.com')!,
      clock: clock,
      client: MockClient.streaming((request, _) async {
        final trigger = (request as http.Abortable).abortTrigger!;
        unawaited(trigger.then((_) => aborted = true));
        return http.StreamedResponse(body.stream, 200);
      }),
    );
    final result = failureOf(
      transport.send('GET', path, timeout: const Duration(seconds: 15)),
    );
    await pumpEventQueue();
    expect(aborted, isFalse);
    await clock.elapse(const Duration(seconds: 15));
    expect(await result, isA<TimeoutFailure>());
    expect(aborted, isTrue);
  });

  group('401', () {
    /// Chỉ nhận token mới.
    void acceptOnly(String token) => h.on(
      fullPath,
      (request) => bearer(request) == 'Bearer $token'
          ? reply(200, '"ok"')
          : reply(401, errorJson('hết hạn')),
    );

    test('5 request cùng 401 chỉ làm mới một lần', () async {
      acceptOnly('access-2');
      h.on(refreshPath, (_) => tokens('2'));
      final results = await Future.wait([
        for (var i = 0; i < 5; i++) h.api.get(path),
      ]);
      expect(results, everyElement('ok'));
      expect(h.sentTo(refreshPath), hasLength(1));
      expect(h.sentTo(fullPath), hasLength(10));
    });

    test('401 về muộn thì dùng luôn token mới', () async {
      final late = Completer<http.Response>();
      h.on(
        fullPath,
        (request) => bearer(request) == 'Bearer access-1'
            ? late.future
            : reply(200, '"ok"'),
      );
      h.on(refreshPath, (_) => tokens('2'));
      final result = h.api.get(path);
      await pumpEventQueue();
      await h.auth.refresh();
      late.complete(reply(401));
      expect(await result, 'ok');
      expect(h.sentTo(refreshPath), hasLength(1));
    });

    test('POST thử lại giữ nguyên nội dung', () async {
      acceptOnly('access-2');
      h.on(refreshPath, (_) => tokens('2'));
      expect(await h.api.post(path, json: {'client_id': clientId}), 'ok');
      final bodies = {for (final r in h.sentTo(fullPath)) r.body};
      expect(bodies, {'{"client_id":"$clientId"}'});
    });

    test('vẫn 401 thì báo lỗi, chỉ thử lại một lần, không đăng xuất', () async {
      acceptOnly('khong-co');
      h.on(refreshPath, (_) => tokens('2'));
      expect(await failureOf(h.api.get(path)), isA<UnauthorizedFailure>());
      expect(h.sentTo(fullPath), hasLength(2));
      expect(h.sentTo(refreshPath), hasLength(1));
      expect(h.auth.state, isA<SignedIn>());
    });

    test('phiên hết thật thì kết quả thuộc phiên cũ', () async {
      acceptOnly('khong-co');
      h.on(refreshPath, (_) => reply(401));
      expect(await failureOf(h.api.get(path)), isA<SessionChangedFailure>());
      expect(h.auth.state, isA<SignedOut>());
      expect(h.sentTo(fullPath), hasLength(1));
    });

    test('làm mới không được vì mất mạng thì giữ phiên', () async {
      acceptOnly('access-2');
      expect(await failureOf(h.api.get(path)), isA<NetworkFailure>());
      expect(h.auth.state, isA<SignedIn>());
    });

    test('lỗi khác 401 không thử lại', () async {
      h.on(fullPath, (_) => reply(503));
      expect(await failureOf(h.api.post(path)), isA<ServerFailure>());
      expect(h.requests, hasLength(1));
    });
  });

  group('phiên đổi khi request đang bay', () {
    for (final (name, status) in [
      ('thành công', 200),
      ('401', 401),
      ('500', 500),
    ]) {
      test('$name: bỏ kết quả, không gửi lại bằng tài khoản mới', () async {
        final pending = Completer<http.Response>();
        h.on(fullPath, (_) => pending.future);
        final result = failureOf(h.api.post(path));
        await pumpEventQueue();

        h.on(logoutPath, (_) => reply(200));
        await h.auth.signOut();
        h.on(loginPath, (_) => tokens('khac'));
        await h.auth.signIn(email: 'b@example.com', password: 'x');

        pending.complete(reply(status, '{}'));
        expect(await result, isA<SessionChangedFailure>());
        expect(h.sentTo(fullPath), hasLength(1));
        expect(h.sentTo(refreshPath), isEmpty);
      });
    }

    test('chưa đăng nhập thì không gửi gì', () async {
      final signedOut = Harness();
      expect(
        await failureOf(signedOut.api.get(path)),
        isA<SessionChangedFailure>(),
      );
      expect(signedOut.requests, isEmpty);
    });
  });
}
