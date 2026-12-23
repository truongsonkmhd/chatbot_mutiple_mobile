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
| F006 | Giao hội thoại cho đồng nghiệp | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F007 | Trả lời Zalo cá nhân (chỉ chữ), duyệt và bỏ nháp AI | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật | Thử với một tài khoản Zalo thật |
| F008 | Gửi tệp PDF, Word, Excel, TXT, CSV; chặn đính kèm theo kênh | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |

Lần kiểm gần nhất (24/12/2026): `dart format` và `flutter analyze` sạch, `flutter test` 1132/1132 đạt, build được APK bản debug.

Đã thử trên máy ảo Android 15 với máy chủ giả:

- Đăng nhập sai và đúng, giữ phiên khi mở lại, hộp thư, tìm, mất mạng, đăng xuất.
- Tiếp nhận, trả lại AI, đóng, giao đồng nghiệp, ghi chú, gửi tin lỗi rồi gửi lại.
- Gửi ảnh từ thư viện và máy ảnh, gửi PDF; Messenger tách tệp và chữ thành hai tin; Telegram không có nút đính kèm.
- Zalo cá nhân: duyệt nháp, gửi chữ, mất phản hồi (khách nhận một lần), kết quả chưa rõ, gửi lỗi.

Chưa kiểm: điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật, mở lại hội thoại và bỏ nháp trên máy ảo, TalkBack/VoiceOver, hội thoại rất dài trên máy yếu. Bản phát hành chưa có khoá ký riêng.

Giới hạn đã biết: trên Android, tệp rất lớn được nạp vào bộ nhớ trước khi app kiểm dung lượng; một tệp không đọc được làm hỏng cả lượt chọn.

Để đợt sau: thông báo đẩy, đăng nhập SSO, gửi ảnh qua Zalo cá nhân, giao cho nhóm, bố cục hai cột trên máy tính bảng.
