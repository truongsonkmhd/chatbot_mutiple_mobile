import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../repositories/auth_repository.dart';
import '../common/brand_mark.dart';
import 'login_view_model.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final LoginViewModel _viewModel;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _messageKey = GlobalKey();
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    _viewModel = LoginViewModel(widget.auth);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_viewModel.submitting) return;
    // Ẩn bàn phím để thấy kết quả.
    FocusScope.of(context).unfocus();
    await _viewModel.submit(email: _email.text, password: _password.text);
    if (!mounted) return;
    if (_viewModel.emailError != null) {
      _emailFocus.requestFocus();
    } else if (_viewModel.passwordError != null) {
      _passwordFocus.requestFocus();
    } else if (_viewModel.error != null) {
      // Chữ lớn: khung lỗi có thể đang nằm ngoài màn hình.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final message = _messageKey.currentContext;
        if (message != null) unawaited(Scrollable.ensureVisible(message));
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    // Đồng hồ và pin của máy nằm trên nền xanh.
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(context),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.xl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSizes.maxFormWidth,
                    ),
                    child: AutofillGroup(
                      child: ListenableBuilder(
                        listenable: _viewModel,
                        builder: (context, _) => _form(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _brand(BuildContext context) {
    final colors = AppColors.of(context);
    // Màn thấp thì nhường chỗ cho ô nhập.
    final short = MediaQuery.sizeOf(context).height < 640;
    return ColoredBox(
      color: colors.header,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: short ? AppSpacing.sm : 40,
          ),
          child: Flex(
            direction: short ? Axis.horizontal : Axis.vertical,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSpacing.md,
            children: [
              BrandMark(size: short ? 40 : 72),
              Flexible(
                flex: short ? 1 : 0,
                child: Text(
                  AppStrings.appName,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(color: colors.onHeader),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final submitting = _viewModel.submitting;
    final error = _viewModel.error;
    final message = error ?? _viewModel.notice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(AppStrings.loginTitle, style: text.headlineSmall),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(AppStrings.loginSubtitle, style: muted),
        const SizedBox(height: AppSpacing.xl),
        if (message != null) ...[
          _MessageBox(key: _messageKey, text: message, isError: error != null),
          const SizedBox(height: AppSpacing.lg),
        ],
        TextField(
          controller: _email,
          focusNode: _emailFocus,
          readOnly: submitting,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => _viewModel.emailChanged(),
          decoration: InputDecoration(
            labelText: AppStrings.email,
            hintText: AppStrings.emailHint,
            errorText: _viewModel.emailError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          controller: _password,
          focusNode: _passwordFocus,
          readOnly: submitting,
          obscureText: !_showPassword,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => _viewModel.passwordChanged(),
          onSubmitted: (_) => unawaited(_submit()),
          decoration: InputDecoration(
            labelText: AppStrings.password,
            errorText: _viewModel.passwordError,
            errorMaxLines: 3,
            suffixIcon: IconButton(
              tooltip: _showPassword
                  ? AppStrings.hidePassword
                  : AppStrings.showPassword,
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: Icon(
                _showPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            disabledForegroundColor: scheme.onSurfaceVariant,
          ),
          onPressed: submitting ? null : () => unawaited(_submit()),
          child: Semantics(
            liveRegion: submitting,
            child: Text(
              submitting ? AppStrings.signingIn : AppStrings.signIn,
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          AppStrings.forgotPassword,
          style: muted,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({super.key, required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : AppColors.of(context).warn;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          border: Border.all(color: color.withValues(alpha: .35)),
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.info_outline,
                size: 20,
                color: color,
              ),
              Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
            ],
          ),
        ),
      ),
    );
  }
}
