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
| F007 | Trả lời Zalo cá nhân bằng chữ, duyệt và bỏ nháp AI | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật | Thử với một tài khoản Zalo thật |
| F008 | Gửi tệp PDF, Word, Excel, TXT, CSV; chặn đính kèm theo kênh | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F009 | Thông báo đẩy khi có tin mới (Android) | implemented | test tự động đạt; đã nhận thông báo thật qua Google trên máy ảo Android 15, gửi từ máy chủ giả; chưa chạy điện thoại thật, máy chủ thật; iOS chưa hỗ trợ | Thử trên điện thoại với máy chủ thật |
| F010 | Gửi ảnh qua Zalo cá nhân, kèm hoặc không kèm chữ | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật | Thử với một tài khoản Zalo thật |
| F011 | Hai cột trên máy tính bảng: danh sách bên trái, hội thoại bên phải | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15 đặt cỡ màn hình máy tính bảng; chưa chạy điện thoại thật, iOS, máy chủ thật, máy tính bảng thật | Thử trên máy tính bảng thật |
| F012 | Hội thoại rất dài (đã thử 3.000 tin) | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật, máy yếu | Thử trên điện thoại cấu hình thấp |
| F013 | Khách hàng: danh sách, tìm, lọc, chi tiết, sửa, đánh dấu là khách | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F014 | Trang cá nhân: tên, ảnh đại diện, đổi mật khẩu, bật tắt đang trực | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F015 | Phiếu hỗ trợ: danh sách, chi tiết, nhận, giải quyết, ghi chú, nhắn khách, tạo từ hội thoại | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F016 | Báo cáo: số liệu theo kỳ, biểu đồ, cảm xúc khách, bảng nhân viên | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |
| F017 | Giao diện kiểu ứng dụng nhắn tin: thanh trên xanh có ô tìm, bốn mục ở thanh dưới, bong bóng mới; danh sách và bộ lọc gọn, màn chi tiết chia khối, biểu tượng app và màn chờ riêng; sáng và tối | implemented | test tự động đạt với máy chủ giả; đã chạy trên máy ảo Android 15; chưa chạy điện thoại thật, iOS, máy chủ thật | Thử trên điện thoại với máy chủ thật |

Lần kiểm gần nhất (24/12/2026): `dart format` và `flutter analyze` sạch, `flutter test` 1447/1447 đạt, kiểm thử Kotlin 32/32 đạt, build được APK bản debug và bản phát hành.

Đã thử trên máy ảo Android 15 với máy chủ giả:

- Đăng nhập sai và đúng, giữ phiên khi mở lại, hộp thư, tìm, mất mạng, đăng xuất.
- Tiếp nhận, trả lại AI, đóng, mở lại, giao đồng nghiệp, ghi chú, gửi tin lỗi rồi gửi lại.
- Gửi ảnh từ thư viện và máy ảnh, gửi PDF; Messenger tách tệp và chữ thành hai tin; Telegram không có nút đính kèm.
- Zalo cá nhân: duyệt nháp, gửi chữ, mất phản hồi (khách nhận một lần), kết quả chưa rõ, gửi lỗi, bỏ nháp.
- Thông báo: đến cả khi app đã tắt khỏi bộ nhớ, chạm mở đúng hội thoại, không báo hội thoại đang xem, gửi thử, đăng xuất thì thôi nhận, bị chặn quyền thì mời mở cài đặt máy.
- Bản phát hành (mã đã nén): nhận thông báo khi app đã tắt; chọn cùng lúc tệp 734 MB và tệp nhỏ thì chỉ loại tệp nặng.
- Cỡ chữ 200%: hộp thư và hội thoại vẫn đọc và bấm được.
- Zalo cá nhân: gửi hai ảnh kèm chữ (khách nhận một lần), gửi ảnh lỗi rồi soạn lại, kết quả chưa rõ thì không tự gửi lại.
- Hội thoại 3.000 tin: mở, cuộn ngược, nút về tin mới nhất.
- Cỡ màn hình máy tính bảng, dọc và ngang, sáng và tối: hai cột, đổi hội thoại, xoay máy và đổi cỡ vẫn giữ chữ đang gõ; tiếp nhận xong dòng bên trái đổi ngay.
- Khách hàng: xem, sửa (số điện thoại trùng bị từ chối), đánh dấu là khách, mở hội thoại của khách rồi quay lại.
- Trang cá nhân: đổi ảnh từ thư viện, bật tắt đang trực, đổi mật khẩu sai rồi đúng.
- Phiếu hỗ trợ: nhận phiếu, nhắn khách (gửi một lần), giải quyết, tạo phiếu từ hội thoại.
- Báo cáo: xem 7 ngày, biểu đồ, bảng nhân viên.
- Giao diện mới (F017): bốn mục ở thanh dưới, hội thoại, gửi tin; nền sáng, nền tối, chữ 200%, cỡ màn hình máy tính bảng.

Chưa kiểm: điện thoại thật, iOS, máy chủ thật, tài khoản Zalo thật, TalkBack/VoiceOver, máy tính bảng và máy gập thật, ảnh HEIC và máy ảnh thật, hội thoại rất dài trên máy yếu. Bản phát hành chưa có khoá ký riêng.

Giới hạn đã biết:

- Thông báo cần Google Play services và máy chủ bật thông báo đẩy; bấm "Buộc dừng" trong cài đặt máy thì không nhận cho tới khi mở lại app; màn hình khoá hiện tên khách trừ khi máy đặt ẩn nội dung nhạy cảm.
- Số điện thoại của khách phải ghi kèm mã nước.
- Mở lại app không tự bật "Đang trực"; đăng nhập lại mới tự bật.
- Phiếu có trên 200 hoạt động có thể chưa hiện hoạt động mới nhất.
- Báo cáo chưa có danh sách phiên cần chú ý.
- Tắt app khi tin Zalo có ảnh đang lỗi thì "Soạn lại" chỉ còn chữ.
- Email chỉ đổi được trên bản web.
- Trên máy tính bảng, phím Tab chưa chuyển qua lại giữa hai cột.

Để đợt sau: thông báo đẩy trên iOS (cần tài khoản Apple Developer), đăng nhập SSO, giao cho nhóm. Cài đặt bot, kho kiến thức, quản lý nhân viên và cài đặt tổ chức vẫn làm trên bản web.
