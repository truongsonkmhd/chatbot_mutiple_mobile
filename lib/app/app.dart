import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../repositories/auth_repository.dart';
import 'dependencies.dart';
import 'strings.dart';
import 'theme.dart';

typedef LoginBuilder = Widget Function(
  BuildContext context,
  AppDependencies dependencies,
);

/// [onOpen] hoàn tất khi người dùng đóng hội thoại và về lại hộp thư.
typedef InboxBuilder = Widget Function(
  BuildContext context,
  AppDependencies dependencies,
  Future<void> Function(String sessionId) onOpen,
);
typedef ConversationBuilder = Widget Function(
  BuildContext context,
  AppDependencies dependencies,
  String sessionId,
);

// TODO(F001): thay bằng LoginScreen.
Widget _pendingLogin(BuildContext context, AppDependencies dependencies) =>
    const PendingScreen('TODO(F001): màn đăng nhập');

// TODO(F002): thay bằng InboxScreen.
Widget _pendingInbox(
  BuildContext context,
  AppDependencies dependencies,
  Future<void> Function(String sessionId) onOpen,
) => const PendingScreen('TODO(F002): màn hộp thư');

// TODO(F003): thay bằng ConversationScreen.
Widget _pendingConversation(
  BuildContext context,
  AppDependencies dependencies,
  String sessionId,
) => const PendingScreen('TODO(F003): màn hội thoại');

/// Gốc của app: chọn màn theo phiên đăng nhập.
class ChatBotMultiApp extends StatefulWidget {
  const ChatBotMultiApp({
    super.key,
    required this.dependencies,
    this.loginBuilder = _pendingLogin,
    this.inboxBuilder = _pendingInbox,
    this.conversationBuilder = _pendingConversation,
  });

  final AppDependencies dependencies;
  final LoginBuilder loginBuilder;
  final InboxBuilder inboxBuilder;
  final ConversationBuilder conversationBuilder;

  @override
  State<ChatBotMultiApp> createState() => _ChatBotMultiAppState();
}

/// Hội thoại đang mở, kèm người mở.
typedef _OpenConversation = ({String userId, String sessionId});

class _ChatBotMultiAppState extends State<ChatBotMultiApp> {
  _OpenConversation? _open;

  AuthRepository get _auth => widget.dependencies.auth;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
    unawaited(_auth.restore());
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    // Chỉ mở lại hội thoại cho đúng người vừa bị hết phiên.
    switch (_auth.state) {
      case SignedOut(:final reason) when reason != SignedOutReason.expired:
        _open = null;
      case SignedIn(:final user) when user.id != _open?.userId:
        _open = null;
      default:
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = _auth.state;
    final home = switch (state) {
      SessionRestoring() => const SplashScreen(),
      SignedOut() => Builder(
        builder: (context) => widget.loginBuilder(context, widget.dependencies),
      ),
      SignedIn(:final user) when !user.canViewChats => NoAccessScreen(
        auth: _auth,
      ),
      SignedIn(:final user) => _InboxHost(
        dependencies: widget.dependencies,
        inboxBuilder: widget.inboxBuilder,
        conversationBuilder: widget.conversationBuilder,
        resumeSessionId: _open?.sessionId,
        onOpened: (sessionId) =>
            _open = (userId: user.id, sessionId: sessionId),
        onClosed: () => _open = null,
      ),
    };
    final canView = state is SignedIn && state.user.canViewChats;
    return _AppShell(
      // Đổi phiên hoặc mất quyền xem: bỏ mọi route và hộp thoại cũ.
      key: ValueKey((_auth.epoch, canView)),
      home: home,
    );
  }
}

/// Giữ hộp thư ở dưới, mở hội thoại chồng lên.
class _InboxHost extends StatefulWidget {
  const _InboxHost({
    required this.dependencies,
    required this.inboxBuilder,
    required this.conversationBuilder,
    required this.resumeSessionId,
    required this.onOpened,
    required this.onClosed,
  });

  final AppDependencies dependencies;
  final InboxBuilder inboxBuilder;
  final ConversationBuilder conversationBuilder;
  final String? resumeSessionId;
  final ValueChanged<String> onOpened;
  final VoidCallback onClosed;

  @override
  State<_InboxHost> createState() => _InboxHostState();
}

class _InboxHostState extends State<_InboxHost> {
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    final resume = widget.resumeSessionId;
    if (resume == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_open(resume));
    });
  }

  Future<void> _open(String sessionId) async {
    // Chạm nhanh hai lần chỉ mở một màn.
    if (_showing) return;
    _showing = true;
    widget.onOpened(sessionId);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) =>
            widget.conversationBuilder(context, widget.dependencies, sessionId),
      ),
    );
    // Hết phiên cũng gỡ màn này: khi đó giữ lại để mở tiếp sau đăng nhập.
    if (!mounted) return;
    _showing = false;
    widget.onClosed();
  }

  @override
  Widget build(BuildContext context) =>
      widget.inboxBuilder(context, widget.dependencies, _open);
}

/// Hiện khi thiếu hoặc sai `API_BASE_URL`.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key});

  @override
  Widget build(BuildContext context) => const _AppShell(
    home: _MessageScreen(
      title: AppStrings.configTitle,
      body: '${AppStrings.configBody}\n\n${AppStrings.configHint}',
    ),
  );
}

/// App chỉ có một khung tạm, dùng khi chưa nối tầng dữ liệu.
class PendingApp extends StatelessWidget {
  const PendingApp(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => _AppShell(home: PendingScreen(label));
}

class _AppShell extends StatelessWidget {
  const _AppShell({super.key, required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppStrings.appName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: ThemeMode.system,
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: home,
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: CircularProgressIndicator(semanticsLabel: AppStrings.loading),
    ),
  );
}

class NoAccessScreen extends StatelessWidget {
  const NoAccessScreen({super.key, required this.auth});
  final AuthRepository auth;

  @override
  Widget build(BuildContext context) => _MessageScreen(
    body: AppStrings.noAccess,
    action: FilledButton(
      onPressed: () => unawaited(confirmSignOut(context, auth)),
      child: const Text(AppStrings.signOut),
    ),
  );
}

/// Khung tạm cho màn chưa làm.
class PendingScreen extends StatelessWidget {
  const PendingScreen(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => _MessageScreen(body: label);
}

class _MessageScreen extends StatelessWidget {
  const _MessageScreen({this.title, required this.body, this.action});
  final String? title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.maxFormWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.lg,
                children: [
                  if (title case final title?)
                    Text(
                      title,
                      style: text.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                  Text(
                    body,
                    style: text.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  ?action,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hỏi lại rồi đăng xuất. Dùng chung cho mọi nút "Đăng xuất".
Future<void> confirmSignOut(BuildContext context, AuthRepository auth) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(AppStrings.signOutTitle),
      content: const Text(AppStrings.signOutBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text(AppStrings.signOut),
        ),
      ],
    ),
  );
  if (confirmed ?? false) await auth.signOut();
}
