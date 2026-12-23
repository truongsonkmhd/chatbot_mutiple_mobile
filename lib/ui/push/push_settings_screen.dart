import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/push_controller.dart';
import '../../app/push_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/failure.dart';
import '../../models/push.dart';
import '../common/failure_text.dart';
import 'push_kinds_view_model.dart';
import 'push_status_text.dart';

class PushSettingsScreen extends StatefulWidget {
  const PushSettingsScreen({super.key, required this.push});

  final PushController push;

  @override
  State<PushSettingsScreen> createState() => _PushSettingsScreenState();
}

class _PushSettingsScreenState extends State<PushSettingsScreen> {
  late final PushKindsViewModel _kinds;
  bool _testing = false;

  PushController get _push => widget.push;

  @override
  void initState() {
    super.initState();
    _kinds = PushKindsViewModel(
      _push.repository,
      onError: (failure) =>
          _show(_withReason(PushStrings.kindNotSaved, failure)),
    );
    unawaited(_kinds.load());
    unawaited(_push.wanted ? _push.recheck() : _push.inspect());
  }

  @override
  void dispose() {
    _kinds.dispose();
    super.dispose();
  }

  static String _withReason(String text, AppFailure? failure) =>
      failure == null ? text : '$text ${failureText(failure)}';

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _toggle(bool on) {
    if (on) {
      unawaited(_push.turnOn());
    } else {
      _push.turnOff();
    }
  }

  Future<void> _sendTest() async {
    setState(() => _testing = true);
    String? message;
    try {
      await _push.repository.sendTest();
      message = PushStrings.testSent;
    } on SessionChangedFailure {
      // Cả màn sắp bị gỡ.
    } catch (error) {
      message = error is AppFailure
          ? failureText(error)
          : AppStrings.errorUnknown;
    }
    if (!mounted) return;
    setState(() => _testing = false);
    if (message != null) _show(message);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(PushStrings.title)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
          child: ListenableBuilder(
            listenable: Listenable.merge([_push, _kinds]),
            builder: (context, _) => ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              children: [
                _heading(PushStrings.thisDevice),
                ..._device(),
                const SizedBox(height: AppSpacing.lg),
                const Divider(),
                _heading(PushStrings.kinds),
                _text(PushStrings.kindsScope),
                ..._kindRows(),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _device() {
    final status = _push.status;
    final canSwitch = switch (status) {
      PushStatus.checking ||
      PushStatus.off ||
      PushStatus.turningOn ||
      PushStatus.on ||
      PushStatus.error => true,
      _ => false,
    };
    final (label, action) = switch (status) {
      PushStatus.blocked => (
        PushStrings.openSettings,
        () => unawaited(openPushSettings(context, _push)),
      ),
      PushStatus.serverOff => (
        PushStrings.checkAgain,
        () => unawaited(_push.recheck()),
      ),
      PushStatus.error => (AppStrings.retry, () => unawaited(_push.turnOn())),
      PushStatus.on => (
        _testing ? PushStrings.sendingTest : PushStrings.sendTest,
        _testing ? null : () => unawaited(_sendTest()),
      ),
      _ => (null, null),
    };
    return [
      if (canSwitch)
        SwitchListTile(
          title: const Text(PushStrings.deviceSwitch),
          value: _push.wanted,
          onChanged: _toggle,
        ),
      _text(
        pushStatusText(_push),
        color: status == PushStatus.error
            ? Theme.of(context).colorScheme.error
            : null,
        live: true,
      ),
      if (label != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            0,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(onPressed: action, child: Text(label)),
          ),
        ),
    ];
  }

  List<Widget> _kindRows() {
    if (_kinds.failed) {
      return [
        _text(PushStrings.kindsFailed, live: true),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              onPressed: () => unawaited(_kinds.load()),
              child: const Text(AppStrings.retry),
            ),
          ),
        ),
      ];
    }
    return [
      for (final kind in PushKind.values)
        if (_kinds[kind] case final enabled?)
          SwitchListTile(
            title: Text(PushStrings.kindLabel(kind)),
            value: enabled,
            onChanged: (value) => unawaited(_kinds.set(kind, value)),
          ),
      if (_kinds[PushKind.newMessage] == null) _text(PushStrings.kindsLoading),
    ];
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.xs,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _text(String text, {Color? color, bool live = false}) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xs,
    ),
    child: Semantics(
      container: live,
      liveRegion: live,
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
