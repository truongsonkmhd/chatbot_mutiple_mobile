import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color ink, Color background) {
  final a = Color.alphaBlend(ink, background).computeLuminance();
  final b = background.computeLuminance();
  return (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
}

void main() {
  for (final (name, theme, colors) in [
    ('sáng', AppTheme.light, AppColors.light),
    ('tối', AppTheme.dark, AppColors.dark),
  ]) {
    test('giao diện $name: chữ đọc được trên nền của nó', () {
      final scheme = theme.colorScheme;
      final page = theme.scaffoldBackgroundColor;
      final pairs = <String, (Color, Color)>{
        'chữ trên trang': (scheme.onSurface, page),
        'chữ phụ trên trang': (scheme.onSurfaceVariant, page),
        'chữ phụ trên thẻ': (scheme.onSurfaceVariant, scheme.surface),
        'chữ phụ ở dòng đang mở': (
          scheme.onSurfaceVariant,
          colors.selectedFill,
        ),
        'nhãn trung tính': (scheme.onSurfaceVariant, colors.neutralFill),
        'nút chữ': (scheme.primary, scheme.surface),
        'nút chữ trên trang': (scheme.primary, page),
        'chip đang chọn': (scheme.onPrimaryContainer, scheme.primaryContainer),
        'nút chính': (colors.onAccentSolid, colors.accentSolid),
        'thanh trên': (colors.onHeader, colors.header),
        'bong bóng nhân viên': (colors.text2, colors.teamBubble),
        'tên đồng nghiệp': (scheme.primary, colors.teamBubble),
        'giờ trong bong bóng nhân viên': (
          scheme.onSurfaceVariant,
          colors.teamBubble,
        ),
        'giờ trong bong bóng AI': (scheme.onSurfaceVariant, colors.aiBubble),
        'ngày trên nền hội thoại': (
          scheme.onSurfaceVariant,
          colors.threadBackground,
        ),
        'lỗi trên nền hội thoại': (scheme.error, colors.threadBackground),
        'nút gửi lại': (scheme.primary, colors.threadBackground),
        'bong bóng khách': (colors.text2, colors.customerBubble),
        'bong bóng AI': (colors.text2, colors.aiBubble),
        'nhãn AI': (colors.aiInk, colors.aiBubble),
        'ghi chú': (colors.teal, colors.noteBackground),
        'đang chờ': (colors.warn, colors.waitingBackground),
        'chờ đã lâu': (colors.warn, colors.waitingLateBackground),
        'lỗi trên trang': (scheme.error, page),
        'lỗi trên thẻ': (scheme.error, scheme.surface),
        'đang chờ ở hàng lọc': (colors.warn, scheme.surface),
        'AI trong danh sách': (colors.aiInk, scheme.surface),
        for (final (index, avatar) in AppColors.avatars.indexed)
          'ảnh đại diện $index': (Colors.white, avatar),
      };
      for (final MapEntry(:key, value: (ink, background)) in pairs.entries) {
        expect(
          _contrast(ink, background),
          greaterThanOrEqualTo(4.5),
          reason: key,
        );
      }
    });
  }
}
