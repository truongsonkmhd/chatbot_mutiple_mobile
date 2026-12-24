import '../models/outgoing_attachment.dart';
import 'strings.dart';

/// Chữ tiếng Việt của phần gửi ảnh qua Zalo cá nhân.
abstract final class ZaloImageStrings {
  static const _max = 5;
  static const limitReached = 'Đã đủ $_max ảnh cho một tin.';
  static const trimmed = 'Mỗi tin tối đa $_max ảnh nên một số đã bị bỏ.';
  static const refused =
      'Máy chủ không nhận tin này. Hãy soạn lại, đổi ảnh hoặc sửa chữ.';
  static const gone = 'Ảnh không còn trong máy. Hãy chọn lại.';

  /// Ảnh bị bỏ khi chọn, gom theo lý do. [count] tính cả ảnh không rõ lý do.
  static String rejected(int count, List<FileProblem> problems) {
    final counts = <String, int>{};
    for (final problem in problems) {
      counts.update(_problem(problem), (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final MapEntry(key: reason, value: n) in counts.entries)
        'Đã bỏ ${AppStrings.imageCount(n)}: $reason.',
      if (count > problems.length)
        AppStrings.imagesRejected(count - problems.length),
    ].join(' ');
  }

  static String _problem(FileProblem problem) => switch (problem) {
    FileProblem.wrongType => 'Zalo chỉ nhận ảnh JPG hoặc PNG',
    FileProblem.tooLarge => 'thu nhỏ rồi vẫn quá 2 MB',
    FileProblem.overLimit => 'mỗi tin tối đa $_max ảnh',
    FileProblem.empty || FileProblem.unreadable => 'không đọc được',
  };
}
