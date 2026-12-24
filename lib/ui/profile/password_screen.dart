import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/profile_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/failure.dart';
import '../../repositories/profile_repository.dart';
import '../common/failure_text.dart';
import '../common/section_views.dart';

/// Đổi mật khẩu. Trả true khi đã đổi.
///
/// Mật khẩu chỉ nằm trong ba ô nhập, và mất cùng màn.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen(this.profile, {super.key});

  final ProfileRepository profile;

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Cùng luật với server.
  static bool _isStrong(String password) =>
      password.runes.length >= 8 &&
      [
            RegExp('[A-Z]'),
            RegExp('[a-z]'),
            RegExp('[0-9]'),
            RegExp('[^A-Za-z0-9]'),
          ].where((kind) => kind.hasMatch(password)).length >=
          3;

  String? get _problem {
    if (_current.text.isEmpty) return ProfileStrings.currentRequired;
    if (!_isStrong(_next.text)) return ProfileStrings.passwordWeak;
    if (_next.text != _confirm.text) return ProfileStrings.passwordMismatch;
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (_problem case final problem?) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    var changed = false;
    var unknown = false;
    String? error;
    try {
      await widget.profile.changePassword(
        current: _current.text,
        next: _next.text,
      );
      changed = true;
    } on SessionChangedFailure {
      return;
    } on AppFailure catch (failure) {
      unknown = failure.outcomeUnknown;
      error = unknown ? ProfileStrings.passwordUnknown : _explain(failure);
    } catch (_) {
      error = ProfileStrings.passwordFailed;
    }
    if (!mounted) return;
    if (changed || unknown) {
      _next.clear();
      _confirm.clear();
    }
    _current.clear();
    // Chạm thông báo có thể đã đóng màn này trong lúc lưu.
    if (changed) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  static String _explain(AppFailure failure) {
    if (failure is BadRequestFailure) {
      final detail = failure.detail?.toLowerCase() ?? '';
      if (detail.contains('current password')) {
        return ProfileStrings.currentWrong;
      }
      if (detail.contains('must')) return ProfileStrings.passwordWeak;
    }
    return '${ProfileStrings.passwordFailed} ${failureText(failure)}';
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(title: const Text(ProfileStrings.changePassword)),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              const Text(ProfileStrings.othersSignedOut),
              const SizedBox(height: AppSpacing.lg),
              _field(_current, ProfileStrings.currentPassword),
              const SizedBox(height: AppSpacing.lg),
              _field(
                _next,
                ProfileStrings.newPassword,
                helper: ProfileStrings.passwordRule,
              ),
              const SizedBox(height: AppSpacing.lg),
              _field(_confirm, ProfileStrings.confirmPassword, last: true),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(AppStrings.showPassword),
                value: _show,
                onChanged: (show) => setState(() => _show = show ?? false),
              ),
              if (_error case final error?) ...[
                FormError(error),
                const SizedBox(height: AppSpacing.lg),
              ],
              FilledButton(
                onPressed: _saving ? null : () => unawaited(_save()),
                child: Text(
                  _saving
                      ? ProfileStrings.changing
                      : ProfileStrings.changePassword,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    String? helper,
    bool last = false,
  }) => TextField(
    controller: controller,
    readOnly: _saving,
    obscureText: !_show,
    keyboardType: TextInputType.visiblePassword,
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onSubmitted: last ? (_) => unawaited(_save()) : null,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 5,
    ),
  );
}
