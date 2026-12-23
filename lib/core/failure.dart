sealed class AppFailure implements Exception {
  const AppFailure();

  /// Server có thể đã làm xong: phải đối chiếu trước khi báo thất bại.
  bool get outcomeUnknown => false;
}

final class NetworkFailure extends AppFailure {
  const NetworkFailure();
  @override
  bool get outcomeUnknown => true;
}

final class TimeoutFailure extends AppFailure {
  const TimeoutFailure();
  @override
  bool get outcomeUnknown => true;
}

final class ServerFailure extends AppFailure {
  const ServerFailure(this.statusCode);
  final int statusCode;
  @override
  bool get outcomeUnknown => true;
}

/// JSON hỏng, 3xx hoặc mã không ngờ tới.
final class UnexpectedResponseFailure extends AppFailure {
  const UnexpectedResponseFailure();
  @override
  bool get outcomeUnknown => true;
}

/// `detail` là lời của server; chỉ hiển thị, không ghi log.
sealed class RejectedFailure extends AppFailure {
  const RejectedFailure([this.detail]);
  final String? detail;
}

final class BadRequestFailure extends RejectedFailure {
  const BadRequestFailure([super.detail]);
}

final class UnauthorizedFailure extends RejectedFailure {
  const UnauthorizedFailure([super.detail]);
}

final class ForbiddenFailure extends RejectedFailure {
  const ForbiddenFailure([super.detail]);
}

final class NotFoundFailure extends RejectedFailure {
  const NotFoundFailure([super.detail]);
}

final class ConflictFailure extends RejectedFailure {
  const ConflictFailure([super.detail]);
}

final class ValidationFailure extends RejectedFailure {
  const ValidationFailure([super.detail]);
}

final class RateLimitedFailure extends RejectedFailure {
  const RateLimitedFailure([super.detail]);
}

/// Kết quả thuộc phiên cũ. ViewModel bỏ qua, không hiện lỗi.
final class SessionChangedFailure extends AppFailure {
  const SessionChangedFailure();
}

final class StorageFailure extends AppFailure {
  const StorageFailure();
}
