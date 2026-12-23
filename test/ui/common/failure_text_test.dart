import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/ui/common/failure_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mất mạng và quá giờ', () {
    expect(failureText(const NetworkFailure()), AppStrings.errorNetwork);
    expect(failureText(const TimeoutFailure()), AppStrings.errorNetwork);
  });

  test('lỗi không có lời của server', () {
    for (final failure in const <AppFailure>[
      ServerFailure(500),
      UnexpectedResponseFailure(),
      ConflictFailure(),
    ]) {
      expect(failureText(failure), AppStrings.errorUnknown);
    }
    expect(failureText(const StorageFailure()), AppStrings.errorStorage);
  });

  test('lời tiếng Việt của server hiện nguyên', () {
    const detail = 'Tài khoản đã bị khoá.';
    expect(failureText(const ForbiddenFailure(' $detail ')), detail);
  });

  test('lời tiếng Anh, rỗng hoặc lẫn tên tiếng Việt không hiện', () {
    for (final detail in [
      'Session not found',
      '  ',
      'Résumé rejected',
      'This conversation is held by Nguyễn Văn Ưng',
    ]) {
      expect(
        failureText(BadRequestFailure(detail)),
        AppStrings.errorUnknown,
        reason: detail,
      );
    }
  });
}
