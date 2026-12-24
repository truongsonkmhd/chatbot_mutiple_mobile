import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../app/config.dart';
import '../core/clock.dart';
import '../core/failure.dart';
import 'api_auth_repository.dart';

/// Một tệp gửi bằng biểu mẫu nhiều phần.
typedef FormFile = ({String field, String filename, Uint8List bytes});

/// Gửi một request và đổi mọi lỗi sang [AppFailure]. Không biết gì về phiên.
///
/// Không giữ cookie, không theo chuyển hướng, không ghi log: header, nội dung
/// và URL đều có thể chứa thông tin mật.
final class ApiTransport {
  const ApiTransport({
    required this.config,
    required this.client,
    required this.clock,
  });

  final AppConfig config;
  final http.Client client;
  final Clock clock;

  /// Trả phản hồi 2xx; mã khác thì ném lỗi. Quá [timeout] thì hủy kết nối.
  /// Chỉ truyền một trong bốn: [json], [jsonBytes] (đã mã hóa), [form], [file].
  Future<http.Response> send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, String> headers = const {},
    Object? json,
    Uint8List? jsonBytes,
    Map<String, String>? form,
    FormFile? file,
    required Duration timeout,
  }) async {
    assert([json, jsonBytes, form, file].nonNulls.length <= 1);
    final abort = Completer<void>();
    final url = config.api(path, query);
    final http.BaseRequest request;
    if (file != null) {
      request =
          http.AbortableMultipartRequest(
              method,
              url,
              abortTrigger: abort.future,
            )
            ..files.add(
              http.MultipartFile.fromBytes(
                file.field,
                file.bytes,
                filename: file.filename,
              ),
            );
    } else {
      final plain = http.AbortableRequest(
        method,
        url,
        abortTrigger: abort.future,
      );
      if (json != null || jsonBytes != null) {
        plain
          ..headers['Content-Type'] = 'application/json'
          ..bodyBytes = jsonBytes ?? utf8.encode(jsonEncode(json));
      } else if (form != null) {
        plain.bodyFields = form;
      }
      request = plain;
    }
    request
      ..followRedirects = false
      ..headers['Accept'] = 'application/json'
      ..headers.addAll(headers);

    // Đua với hẹn giờ vì lệnh hủy chưa có tác dụng khi còn đang nối mạng.
    final expired = Completer<http.Response>();
    final timer = clock.timer(timeout, () {
      abort.complete();
      expired.completeError(const TimeoutFailure());
    });
    final http.Response response;
    try {
      response = await Future.any([_exchange(request), expired.future]);
    } on AppFailure {
      rethrow;
    } on Exception {
      throw const NetworkFailure();
    } finally {
      timer.cancel();
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;
    throw _failureFor(response);
  }

  Future<http.Response> _exchange(http.BaseRequest request) async =>
      http.Response.fromStream(await client.send(request));

  /// JSON luôn đọc theo UTF-8. Thân rỗng thì null.
  static Object? decode(http.Response response) =>
      decodeBytes(response.bodyBytes);

  static Object? decodeBytes(Uint8List bytes) {
    if (bytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const UnexpectedResponseFailure();
    }
  }

  static AppFailure _failureFor(http.Response response) {
    final status = response.statusCode;
    if (status >= 500) return ServerFailure(status);
    final detail = _detail(response);
    return switch (status) {
      400 => BadRequestFailure(detail),
      401 => UnauthorizedFailure(detail),
      403 => ForbiddenFailure(detail),
      404 => NotFoundFailure(detail),
      409 => ConflictFailure(detail),
      // 413: tin quá nặng, gửi lại y nguyên cũng vô ích.
      413 || 422 => ValidationFailure(detail),
      429 => RateLimitedFailure(detail),
      _ => const UnexpectedResponseFailure(),
    };
  }

  /// Nhận `detail` là chuỗi hoặc mảng `{msg}`.
  static String? _detail(http.Response response) {
    final Object? body;
    try {
      body = decode(response);
    } on UnexpectedResponseFailure {
      return null;
    }
    if (body is! Map<String, Object?>) return null;
    final text = switch (body['detail']) {
      final String detail => detail,
      final List<Object?> items => [
        for (final item in items)
          if (item case {'msg': final String message}) message,
      ].join('\n'),
      _ => '',
    }.trim();
    return text.isEmpty ? null : text;
  }
}

/// Gọi API bằng phiên hiện tại; trả JSON đã giải mã, null khi thân rỗng.
///
/// Token bị từ chối thì làm mới rồi thử lại đúng một lần. Phiên đổi giữa
/// chừng thì ném [SessionChangedFailure] thay cho mọi kết quả hay lỗi khác.
final class ApiClient {
  ApiClient({
    required this.config,
    required http.Client client,
    required ApiAuthRepository auth,
  }) : _auth = auth,
       _transport = ApiTransport(
         config: config,
         client: client,
         clock: auth.clock,
       );

  static const defaultTimeout = Duration(seconds: 15);

  /// Cho thao tác gửi tới khách: gửi tin và đóng hội thoại.
  static const customerSendTimeout = Duration(seconds: 60);

  /// Cho tin có ảnh hoặc tệp.
  static const attachmentSendTimeout = Duration(seconds: 180);

  final AppConfig config;
  final ApiAuthRepository _auth;
  final ApiTransport _transport;

  Future<Object?> get(
    String path, {
    Map<String, String>? query,
    Duration timeout = defaultTimeout,
  }) => _send(
    'GET',
    path,
    query: query,
    timeout: timeout,
    read: ApiTransport.decode,
  );

  /// Như [get] nhưng trả thân chưa giải mã.
  Future<Uint8List> getBytes(String path) => _send(
    'GET',
    path,
    timeout: defaultTimeout,
    read: (response) => response.bodyBytes,
  );

  /// Như [post] nhưng trả thân chưa giải mã.
  Future<Uint8List> postBytes(
    String path, {
    Object? json,
    Duration timeout = defaultTimeout,
  }) => _send(
    'POST',
    path,
    json: json,
    timeout: timeout,
    read: (response) => response.bodyBytes,
  );

  /// Gọi [callback] mỗi khi phiên đổi, để bỏ dữ liệu của phiên cũ.
  void onSessionChanged(void Function() callback) {
    var epoch = _auth.epoch;
    _auth.addListener(() {
      if (_auth.epoch == epoch) return;
      epoch = _auth.epoch;
      callback();
    });
  }

  Future<Object?> post(
    String path, {
    Map<String, String>? query,
    Object? json,
    Map<String, String>? form,
    Duration timeout = defaultTimeout,
  }) => _send(
    'POST',
    path,
    query: query,
    json: json,
    form: form,
    timeout: timeout,
    read: ApiTransport.decode,
  );

  Future<Object?> put(String path, {required Object json}) => _send(
    'PUT',
    path,
    json: json,
    timeout: defaultTimeout,
    read: ApiTransport.decode,
  );

  Future<Object?> patch(String path, {required Object json}) => _send(
    'PATCH',
    path,
    json: json,
    timeout: defaultTimeout,
    read: ApiTransport.decode,
  );

  Future<Object?> postFile(
    String path, {
    required FormFile file,
    Duration timeout = attachmentSendTimeout,
  }) => _send(
    'POST',
    path,
    file: file,
    timeout: timeout,
    read: ApiTransport.decode,
  );

  Future<Object?> delete(String path, {Object? json}) => _send(
    'DELETE',
    path,
    json: json,
    timeout: defaultTimeout,
    read: ApiTransport.decode,
  );

  /// Như [post] với thân JSON do [encode] tạo. Phiên đổi trong lúc mã hóa thì
  /// không gửi.
  Future<Object?> postEncoded(
    String path, {
    required Future<Uint8List> Function() encode,
    required Duration timeout,
  }) => _send(
    'POST',
    path,
    encode: encode,
    timeout: timeout,
    read: ApiTransport.decode,
  );

  Future<T> _send<T>(
    String method,
    String path, {
    Map<String, String>? query,
    Object? json,
    Future<Uint8List> Function()? encode,
    Map<String, String>? form,
    FormFile? file,
    required Duration timeout,
    required T Function(http.Response response) read,
  }) async {
    final epoch = _auth.epoch;
    final jsonBytes = await encode?.call();
    if (_auth.epoch != epoch) throw const SessionChangedFailure();

    Future<http.Response> attempt(String token) {
      // Không gửi thao tác của phiên cũ bằng token của phiên mới.
      if (_auth.epoch != epoch) throw const SessionChangedFailure();
      return _transport.send(
        method,
        path,
        query: query,
        headers: {'Authorization': 'Bearer $token'},
        json: json,
        jsonBytes: jsonBytes,
        form: form,
        file: file,
        timeout: timeout,
      );
    }

    try {
      final token = await _auth.accessToken();
      http.Response response;
      try {
        response = await attempt(token);
      } on UnauthorizedFailure {
        if (_auth.epoch != epoch) throw const SessionChangedFailure();
        response = await attempt(await _auth.replaceAccessToken(token));
      }
      if (_auth.epoch != epoch) throw const SessionChangedFailure();
      return read(response);
    } on AppFailure {
      if (_auth.epoch != epoch) throw const SessionChangedFailure();
      rethrow;
    }
  }
}
