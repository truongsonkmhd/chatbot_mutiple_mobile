# ChatBotMulti Mobile

App Flutter (Android, iOS) của ChatBotMulti, chuyển dần từng luồng từ web quản lý chatbot đa kênh (kho `Chat-box-community`).

## Lưu ý

Kho này công khai. Không đưa mật khẩu, khoá API, khoá ký hay dữ liệu khách thật vào kho.

## Chạy app

```
flutter pub get
flutter run --dart-define=API_BASE_URL=https://ten-may-chu
flutter test
```

## Bộ điều phối chuyển web sang Flutter

- 9 subagent `wm-*` trong `.claude/agents/`
- Skill `/flutter-migrate` trong `.claude/skills/flutter-migrate/`

Mã web nằm ở kho `Chat-box-community`, đặt cạnh kho này trên máy. Skill chỉ đọc kho web, lấy nhánh `main` làm chuẩn.

```
/flutter-migrate audit
/flutter-migrate plan
/flutter-migrate build F001
/flutter-migrate verify F001
```

Sau mỗi lượt build hoặc verify đạt kiểm, phiên chính commit trên nhánh `feat/<ID>-...` và push. Không push thẳng `main`.
