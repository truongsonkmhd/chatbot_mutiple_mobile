import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/push_controller.dart';
import '../../app/push_strings.dart';
import '../../app/theme.dart';
import 'push_status_text.dart';

/// Dải nhắc bật thông báo, đặt trên [child]. Chiếm tối đa nửa chiều cao và tự
/// cuộn, nên màn thấp hay chữ lớn cũng không tràn.
class PushPromptStrip extends StatelessWidget {
  const PushPromptStrip({super.key, required this.push, required this.child});

  /// null thì chỉ có [child].
  final PushController? push;
  final Widget child;

  Future<void> _enable(BuildContext context, PushController push) async {
    final messenger = ScaffoldMessenger.of(context);
    final status = await push.turnOn();
    final message = switch (status) {
      PushStatus.on => PushStrings.turnedOn,
      PushStatus.off when push.wanted == false => PushStrings.declined,
      PushStatus.error ||
      PushStatus.serverOff ||
      PushStatus.unavailable => pushStatusText(push),
      // Dải nhắc tự đổi theo trạng thái, hoặc lượt này đã bị thay.
      _ => null,
    };
    if (message == null || !messenger.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final push = this.push;
    if (push == null) return child;
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: push,
        builder: (context, _) => Column(
          children: [
            if (push.prompt != PushPrompt.none)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight / 2,
                ),
                child: SingleChildScrollView(child: _strip(context, push)),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }

  Widget _strip(BuildContext context, PushController push) {
    final blocked = push.prompt == PushPrompt.blocked;
    final busy = push.status == PushStatus.turningOn;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.of(context).selectedFill,
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  Expanded(
                    child: Text(
                      blocked ? PushStrings.promptBlocked : PushStrings.prompt,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () => unawaited(
                          blocked
                              ? openPushSettings(context, push)
                              : _enable(context, push),
                        ),
                  child: Text(
                    blocked
                        ? PushStrings.openSettings
                        : busy
                        ? PushStrings.enabling
                        : PushStrings.enable,
                  ),
                ),
                TextButton(
                  onPressed: busy ? null : push.later,
                  child: const Text(PushStrings.later),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
