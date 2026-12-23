# Hồ sơ chuyển web sang Flutter

- App: gốc kho này, nền tảng Android và iOS, Flutter 3.47.9.
- Nguồn web: kho riêng, nhánh `main`. Kho này công khai nên hồ sơ không ghi chi tiết nội bộ của máy chủ.
- Kiến trúc: màn hình + ViewModel (`ChangeNotifier`) → repository → `ApiClient`. Cập nhật bằng thăm dò, dừng khi app chạy nền.
- Địa chỉ máy chủ truyền lúc build: `--dart-define=API_BASE_URL=https://...`

| ID | Luồng | Trạng thái | Bằng chứng | Bước kế tiếp |
|---|---|---|---|---|
| F001 | Đăng nhập, giữ phiên, đăng xuất | implemented | test tự động đạt với máy chủ giả; chưa chạy máy thật, máy chủ thật | Thử trên máy thật |
| F002 | Hộp thư hội thoại | implemented | test tự động đạt với máy chủ giả; chưa chạy máy thật, máy chủ thật | Thử trên máy thật |
| F003 | Chi tiết hội thoại, tiếp nhận, trả lời, trả lại AI, đóng | implemented | test tự động đạt với máy chủ giả; chưa chạy máy thật, máy chủ thật | Thử trên máy thật |
| F004 | Gửi ảnh cho khách từ thư viện và máy ảnh | implemented | test tự động đạt với máy chủ giả; chưa chạy máy thật, máy chủ thật | Thử trên máy thật |
| F005 | Viết ghi chú nội bộ | implemented | test tự động đạt với máy chủ giả; chưa chạy máy thật, máy chủ thật | Thử trên máy thật |

Lần kiểm gần nhất (23/12/2026): `dart format` và `flutter analyze` sạch, `flutter test` 791/791 đạt.

Chưa kiểm: thiết bị thật, máy chủ thật, bàn phím thật, TalkBack/VoiceOver, kho khoá của máy, tải ảnh thành công, hội thoại rất dài trên máy yếu. Bản phát hành chưa có khoá ký riêng.

Để đợt sau: gửi tệp (PDF...), thông báo đẩy, đăng nhập SSO, giao người, trả lời Zalo cá nhân, bố cục hai cột trên máy tính bảng.
