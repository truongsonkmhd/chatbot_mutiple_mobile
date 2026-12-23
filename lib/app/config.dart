import 'package:flutter/foundation.dart';

/// Địa chỉ máy chủ, đặt lúc build bằng `--dart-define=API_BASE_URL=https://...`.
///
/// Chỉ nhận origin (giao thức, tên máy, cổng); app tự thêm [apiPrefix].
final class AppConfig {
  const AppConfig._(this.origin);

  static const apiPrefix = '/api/v1';
  static const _defined = String.fromEnvironment('API_BASE_URL');
  static const _localHosts = {'localhost', '10.0.2.2'};

  final Uri origin;

  /// null khi thiếu hoặc sai: app hiện màn hình cấu hình.
  static AppConfig? fromEnvironment() => tryParse(_defined);

  /// Bắt buộc https. http chỉ được nhận với máy chủ chạy trên máy phát triển,
  /// và chỉ ở bản debug.
  static AppConfig? tryParse(String raw, {bool allowLocalHttp = kDebugMode}) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final secure =
        uri.scheme == 'https' ||
        (uri.scheme == 'http' &&
            allowLocalHttp &&
            _localHosts.contains(uri.host));
    final originOnly =
        uri.userInfo.isEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        !uri.hasQuery &&
        !uri.hasFragment;
    if (!secure || !originOnly) return null;
    return AppConfig._(
      Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
      ),
    );
  }

  /// `api('/users/me')` thành `<origin>/api/v1/users/me`.
  Uri api(String path, [Map<String, String>? query]) => origin.replace(
    path: '$apiPrefix$path',
    queryParameters: query == null || query.isEmpty ? null : query,
  );

  /// Link tệp tương đối thì ghép với origin; link tuyệt đối giữ nguyên.
  Uri resolveFile(String url) => origin.resolve(url);
}
