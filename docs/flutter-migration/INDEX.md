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
| F009 | Thông báo đẩy khi có tin mới (Android) | implemented | test tự động đạt; đã nhận thông báo thật qua Google trên máy ảo Android 15, gửi từ máy chủ giả; chưa chạy điện thoại thật, máy chủ thật; iOS chưa hỗ trợ | Thử trên điện thoại với máy chủ thật |

Lần kiểm gần nhất (24/12/2026): `dart format` và `flutter analyze` sạch, `flutter test` 1208/1208 đạt, kiểm thử Kotlin 32/32 đạt, build được APK bản debug và bản phát hành.

Đã thử trên máy ảo Android 15 với máy chủ giả:

- Đăng nhập sai và đúng, giữ phiên khi mở lại, hộp thư, tìm, mất mạng, đăng xuất.
- Tiếp nhận, trả lại AI, đóng, mở lại, giao đồng nghiệp, ghi chú, gửi tin lỗi rồi gửi lại.
- Gửi ảnh từ thư viện và máy ảnh, gửi PDF; Messenger tách tệp và chữ thành hai tin; Telegram không có nút đính kèm.
- Zalo cá nhân: duyệt nháp, gửi chữ, mất phản hồi (khách nhận một lần), kết quả chưa rõ, gửi lỗi, bỏ nháp.
- Thông báo: đến cả khi app đã tắt khỏi bộ nhớ, chạm mở đúng hội thoại, không báo hội thoại đang xem, gửi thử, đăng xuất thì thôi nhận, bị chặn quyền thì mời mở cài đặt máy.
- Bản phát hành (mã đã nén): nhận thông báo khi app đã tắt; chọn cùng lúc tệp 734 MB và tệp nhỏ thì chỉ loại tệp nặng.
- Cỡ chữ 200%: hộp thư và hội thoại vẫn đọc và bấm được.

Chưa kiểm: điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật, TalkBack/VoiceOver, hội thoại rất dài trên máy yếu. Bản phát hành chưa có khoá ký riêng.

Giới hạn đã biết: thông báo cần Google Play services và máy chủ bật thông báo đẩy; bấm "Buộc dừng" trong cài đặt máy thì không nhận cho tới khi mở lại app; màn hình khoá hiện tên khách trừ khi máy đặt ẩn nội dung nhạy cảm.

Để đợt sau: thông báo đẩy trên iOS (cần tài khoản Apple Developer), đăng nhập SSO, gửi ảnh qua Zalo cá nhân, giao cho nhóm, bố cục hai cột trên máy tính bảng.
