# Hồ sơ chuyển web sang Flutter

- App: gốc kho này, nền tảng Android và iOS, Flutter 3.47.9.
- Nguồn web: kho riêng, nhánh `main`. Kho này công khai nên hồ sơ không ghi chi tiết nội bộ của máy chủ.
- Kiến trúc: màn hình + ViewModel (`ChangeNotifier`) → repository → `ApiClient`. Cập nhật bằng thăm dò, dừng khi app chạy nền.
- Địa chỉ máy chủ truyền lúc build: `--dart-define=API_BASE_URL=https://...`

| ID | Luồng | Trạng thái | Bằng chứng | Bước kế tiếp |
|---|---|---|---|---|
| F001 | Đăng nhập, giữ phiên, đăng xuất | building | – | Dựng nền |
| F002 | Hộp thư hội thoại | planned | – | Sau F001 |
| F003 | Chi tiết hội thoại, tiếp nhận, trả lời, trả lại AI, đóng | planned | – | Sau F002 |

Để đợt sau: gửi ảnh/tệp, thông báo đẩy, đăng nhập SSO, viết ghi chú nội bộ, giao người, trả lời Zalo cá nhân, bố cục hai cột trên máy tính bảng.
