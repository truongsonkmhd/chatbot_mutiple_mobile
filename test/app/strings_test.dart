import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Giờ máy, để kết quả không phụ thuộc múi giờ nơi chạy test.
  final now = DateTime(2026, 12, 23, 14, 30);
  DateTime ago(Duration duration) => now.subtract(duration);

  test('thời gian đã qua', () {
    expect(
      AppStrings.elapsed(ago(const Duration(seconds: 59)), now),
      'vừa xong',
    );
    expect(AppStrings.elapsed(ago(const Duration(minutes: 6)), now), '6 phút');
    expect(AppStrings.elapsed(ago(const Duration(hours: 3)), now), '3 giờ');
    expect(AppStrings.elapsed(ago(const Duration(days: 2)), now), '2 ngày');
    expect(AppStrings.elapsed(DateTime(2026, 12, 15, 9), now), '15 thg 12');
    expect(AppStrings.elapsed(DateTime(2025, 12, 15), now), '15 thg 12, 2025');
    expect(
      AppStrings.elapsed(now.add(const Duration(minutes: 5)), now),
      'vừa xong',
      reason: 'đồng hồ máy chạy chậm hơn server',
    );
  });

  test('chip chờ đánh dấu từ 8 phút', () {
    String chip(int minutes) =>
        AppStrings.chipWaiting(ago(Duration(minutes: minutes)), now);
    expect(chip(0), 'Đang chờ');
    expect(chip(7), 'Đang chờ 7 phút');
    expect(chip(8), 'Đang chờ 8 phút · đã lâu');
  });

  test('thời gian chờ và giờ hết tạm dừng', () {
    expect(AppStrings.waitDuration(0), '1 phút');
    expect(AppStrings.waitDuration(60), '1 giờ');
    expect(AppStrings.waitDuration(125), '2 giờ 5 phút');
    expect(AppStrings.pausedUntil(DateTime(2026, 12, 23, 18, 5), now), '18:05');
    expect(
      AppStrings.pausedUntil(DateTime(2026, 12, 24, 8), now),
      '08:00 ngày mai',
    );
    expect(
      AppStrings.pausedUntil(DateTime(2026, 12, 28, 8), now),
      '08:00, Thứ Hai, 28 thg 12',
    );
  });

  test('vạch ngày theo ngày lịch', () {
    expect(AppStrings.dayLabel(DateTime(2026, 12, 23), now), 'Hôm nay');
    expect(AppStrings.dayLabel(DateTime(2026, 12, 22, 23, 59), now), 'Hôm qua');
    expect(
      AppStrings.dayLabel(DateTime(2026, 12, 21), now),
      'Thứ Hai, 21 thg 12',
    );
  });

  test('cỡ tệp', () {
    expect(AppStrings.fileSize(850), '850 byte');
    expect(AppStrings.fileSize(12 * 1024), '12 KB');
    expect(AppStrings.fileSize(1258291), '1,2 MB');
  });
}
