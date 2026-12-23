# Hồ sơ chuyển web sang Flutter

- App: gốc kho này, nền tảng Android và iOS, Flutter 3.47.9.
- Nguồn web: kho riêng, nhánh `main`. Kho này công khai nên hồ sơ không ghi chi tiết nội bộ của máy chủ.
- Kiến trúc: màn hình + ViewModel (`ChangeNotifier`) → repository → `ApiClient`. Cập nhật bằng thăm dò, dừng khi app chạy nền.
- Địa chỉ máy chủ truyền lúc build: `--dart-define=API_BASE_URL=https://...`

| ID | Luồng | Trạng thái | Bằng chứng | Bước kế tiếp |
|---|---|---|---|---|
| F001 | Đăng nhập, giữ phiên, đăng xuất | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F002 | Hộp thư hội thoại | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F003 | Chi tiết hội thoại, tiếp nhận, trả lời, trả lại AI, đóng | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F004 | Gửi ảnh cho khách từ thư viện và máy ảnh | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F005 | Viết ghi chú nội bộ | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |

Lần kiểm gần nhất (23/12/2026): `dart format` và `flutter analyze` sạch, `flutter test` 792/792 đạt, build được APK bản debug.

Đã thử trên máy ảo Android 15 với máy chủ giả: đăng nhập sai và đúng, giữ phiên khi mở lại, hộp thư, tìm, tiếp nhận, gửi tin lỗi rồi gửi lại, gửi ảnh từ thư viện, ghi chú, mất mạng, đăng xuất.

Chưa kiểm: điện thoại thật, iOS, máy chủ thật, chụp bằng máy ảnh, trả lại AI và đóng hội thoại trên máy ảo, TalkBack/VoiceOver, hội thoại rất dài trên máy yếu. Bản phát hành chưa có khoá ký riêng.

Để đợt sau: gửi tệp (PDF...), thông báo đẩy, đăng nhập SSO, giao người, trả lời Zalo cá nhân, bố cục hai cột trên máy tính bảng.
