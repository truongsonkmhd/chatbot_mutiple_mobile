import 'package:flutter/material.dart';

import '../../app/push_controller.dart';
import '../../app/push_strings.dart';
import '../common/failure_text.dart';

/// Câu giải thích trạng thái thông báo của máy này.
String pushStatusText(PushController push) => switch (push.status) {
  PushStatus.unsupported => PushStrings.unsupported,
  PushStatus.checking => PushStrings.checking,
  PushStatus.off => PushStrings.off,
  PushStatus.turningOn => PushStrings.enabling,
  PushStatus.on => PushStrings.on,
  PushStatus.blocked => PushStrings.blocked,
  PushStatus.serverOff => PushStrings.serverOff,
  PushStatus.unavailable => PushStrings.unavailable,
  PushStatus.error => [
    PushStrings.failed,
    if (push.failure case final failure?) failureText(failure),
  ].join(' '),
};

Future<void> openPushSettings(BuildContext context, PushController push) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await push.openSettings();
  } catch (_) {
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(PushStrings.openSettingsFailed)),
    );
  }
}
