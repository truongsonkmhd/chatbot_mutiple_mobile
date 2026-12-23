import '../../app/strings.dart';
import '../../core/failure.dart';

/// Câu báo lỗi chung. Màn nào có câu riêng cho một mã lỗi thì xét trước.
///
/// ViewModel phải bỏ qua [SessionChangedFailure] trước khi gọi hàm này.
String failureText(AppFailure failure) => switch (failure) {
  NetworkFailure() || TimeoutFailure() => AppStrings.errorNetwork,
  RejectedFailure() => vietnameseDetail(failure) ?? AppStrings.errorUnknown,
  ServerFailure() ||
  UnexpectedResponseFailure() ||
  SessionChangedFailure() => AppStrings.errorUnknown,
  StorageFailure() => AppStrings.errorStorage,
};

/// Lời của server nếu là tiếng Việt. null thì dùng câu của app.
String? vietnameseDetail(RejectedFailure failure) {
  final detail = failure.detail?.trim() ?? '';
  final vietnamese =
      _vietnameseLetter.hasMatch(detail) && !_englishWord.hasMatch(detail);
  return vietnamese ? detail : null;
}

/// Chữ chỉ tiếng Việt có, gồm cả dạng dấu tách rời.
final _vietnameseLetter = RegExp(
  '[ăĂđĐĩĨũŨơƠưƯ\u1EA0-\u1EF9\u0309\u031B\u0323]',
);

/// Câu tiếng Anh có thể chứa tên riêng tiếng Việt.
final _englishWord = RegExp(
  r'\b(the|this|is|are|was|has|have|not|cannot|by|of|and|or|for|with|your?)\b',
  caseSensitive: false,
);
