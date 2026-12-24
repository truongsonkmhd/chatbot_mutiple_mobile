import '../core/failure.dart';
import '../models/outgoing_attachment.dart';
import '../models/user.dart';
import '../repositories/auth_repository.dart';
import '../repositories/profile_repository.dart';
import 'api_auth_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiProfileRepository implements ProfileRepository {
  const ApiProfileRepository(this._api, this._auth);

  static const _me = '/users/me';
  static const _picture = '$_me/profile-pic';

  final ApiClient _api;
  final ApiAuthRepository _auth;

  @override
  Future<void> reload() async {
    final epoch = _auth.epoch;
    final revision = _auth.userRevision;
    final user = userFromJson(await _api.get(_me));
    // Vừa sửa trong lúc đọc: bản vừa đọc có thể đã cũ.
    if (revision != _auth.userRevision) return;
    await _auth.updateUser(epoch, (_) => user);
  }

  @override
  Future<void> rename(String fullName) => _change(
    () => _api.patch(_me, json: {'full_name': fullName}),
    (user, saved) => user.withProfile(fullName: saved.fullName),
    achieved: (user) => user.fullName == fullName,
  );

  @override
  Future<void> setPicture(OutgoingAttachment image) {
    final before = _pathOf(_user.profilePic);
    return _change(
      () => _api.postFile(
        _picture,
        file: (field: 'file', filename: image.filename, bytes: image.bytes),
      ),
      _takePicture,
      // Link ký lại mỗi lần đọc nên chỉ so đường dẫn.
      achieved: (user) =>
          user.profilePic != null && _pathOf(user.profilePic) != before,
    );
  }

  @override
  Future<void> removePicture() => _change(
    () => _api.delete(_picture),
    _takePicture,
    achieved: (user) => user.profilePic == null,
  );

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    await _api.patch(
      _me,
      json: {'current_password': current, 'password': next},
    );
  }

  @override
  Future<void> setOnline(bool online) async {
    final epoch = _auth.epoch;
    final id = Uri.encodeComponent(_user.id);
    await _verified(() async {
      await _api.post('/users/$id/status', json: {'is_online': online});
      await _auth.updateUser(
        epoch,
        (user) => user.withProfile(isOnline: online),
      );
    }, achieved: (user) => user.isOnline == online);
  }

  @override
  Future<Duration?> heartbeat() async {
    final json = jsonObject(await _api.post('$_me/heartbeat'));
    final seconds = optionalField<num>(json, 'interval_seconds');
    return seconds == null || seconds <= 0
        ? null
        : Duration(milliseconds: (seconds * 1000).round());
  }

  @override
  Uri? pictureOf(AppUser user) {
    final path = user.profilePic?.trim() ?? '';
    if (path.isEmpty) return null;
    final Uri url;
    try {
      url = _api.config.resolveFile(path);
    } on FormatException {
      return null;
    }
    return url.isScheme('https') || url.isScheme('http') ? url : null;
  }

  AppUser get _user => switch (_auth.state) {
    SignedIn(:final user) => user,
    _ => throw const SessionChangedFailure(),
  };

  static AppUser _takePicture(AppUser user, AppUser saved) =>
      user.withProfile(profilePic: () => saved.profilePic);

  static String? _pathOf(String? url) =>
      url == null ? null : Uri.tryParse(url)?.path;

  /// [merge] chỉ lấy phần vừa sửa: phản hồi không kèm đủ quyền của người dùng.
  Future<void> _change(
    Future<Object?> Function() send,
    AppUser Function(AppUser user, AppUser saved) merge, {
    required bool Function(AppUser user) achieved,
  }) {
    final epoch = _auth.epoch;
    return _verified(() async {
      final saved = userFromJson(await send());
      await _auth.updateUser(epoch, (user) => merge(user, saved));
    }, achieved: achieved);
  }

  /// Kết quả không rõ thì đọc lại chứ không gửi lại; chưa thấy thay đổi thì
  /// báo lỗi gốc.
  Future<void> _verified(
    Future<void> Function() send, {
    required bool Function(AppUser user) achieved,
  }) async {
    try {
      await send();
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      try {
        await reload();
      } on SessionChangedFailure {
        rethrow;
      } on AppFailure {
        throw failure;
      }
      if (!achieved(_user)) rethrow;
    }
  }
}
