import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/json_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  final malformed = throwsA(isA<UnexpectedResponseFailure>());

  test('đọc đủ user và quyền', () {
    final user = userFromJson(jsonMap(meJson));
    expect(user.id, myUserId);
    expect(user.email, 'nhanvien@example.com');
    expect(user.fullName, 'Nhân Viên A');
    expect(user.organizationId, organizationId);
    expect(user.isActive, isTrue);
    expect(user.isOnline, isTrue);
    expect(user.profilePic, isNull);
    expect(user.roleName, 'Agent');
    expect(user.permissions, manageAssigned);
  });

  test('trường tùy chọn thiếu, null, sai kiểu; trường lạ', () {
    const required = {'id': 'a', 'email': 'e', 'full_name': ''};
    for (final extra in <Map<String, Object?>>[
      {},
      {'role': null, 'is_active': null, 'organization_id': null},
      {'role': 'Agent', 'is_active': 'yes', 'organization_id': 3},
      {
        'role': {'name': 5, 'permissions': 'x'},
        'moi': [1],
      },
      {
        'role': {
          'permissions': [
            null,
            3,
            {'name': null},
            {},
          ],
        },
      },
    ]) {
      final user = userFromJson({...required, ...extra});
      expect(user.permissions, isEmpty, reason: '$extra');
      expect(user.roleName, isNull);
      expect(user.isActive, isNull);
      expect(user.organizationId, isNull);
    }
  });

  test('user hỏng trường bắt buộc', () {
    for (final key in ['id', 'email', 'full_name']) {
      expect(() => userFromJson(jsonMap(meJson)..remove(key)), malformed);
      expect(() => userFromJson(jsonMap(meJson)..[key] = null), malformed);
      expect(() => userFromJson(jsonMap(meJson)..[key] = 1), malformed);
    }
    expect(() => userFromJson(jsonMap(meJson)..['id'] = ' '), malformed);
    for (final value in [null, 'x', <Object?>[]]) {
      expect(() => userFromJson(value), malformed);
    }
  });

  test('phiên hỏng token hoặc user', () {
    for (final key in ['access_token', 'refresh_token']) {
      for (final value in [null, '', 1, 'a b', 'a\r\nb', 'a;b=c', 'a,b']) {
        expect(
          () => sessionFromJson(jsonMap(loginJson)..[key] = value),
          malformed,
          reason: '$key=$value',
        );
      }
    }
    expect(
      () => sessionFromJson(jsonMap(loginJson)..remove('user')),
      malformed,
    );
  });

  test('phiên ghi ra rồi đọc lại không mất gì', () {
    final expiresAt = DateTime.utc(2026, 1, 1, 3);
    final session = sessionFromJson(
      sessionToJson(
        sessionFromJson(jsonMap(loginJson), accessExpiresAt: expiresAt),
      ),
    );
    expect(session.accessToken, 'fake-access');
    expect(session.refreshToken, 'fake-refresh');
    expect(session.accessExpiresAt, expiresAt);
    expect(session.user.fullName, 'Nhân Viên A');
    expect(session.user.roleName, 'Agent');
    expect(session.user.permissions, manageAssigned);
  });
}
