import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/config.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  if (config == null) {
    runApp(const ConfigErrorApp());
    return;
  }
  // TODO(F001): tạo AppDependencies từ lib/data rồi chạy ChatBotMultiApp.
  runApp(const PendingApp('TODO(F001): chưa nối tầng dữ liệu'));
}
