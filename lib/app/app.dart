import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../repositories/auth_repository.dart';
import '../ui/conversation/conversation_screen.dart';
import '../ui/inbox/inbox_screen.dart';
import '../ui/login/login_screen.dart';
import 'dependencies.dart';
import 'push_navigation.dart';
import 'sections.dart';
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

Widget _login(BuildContext context, AppDependencies dependencies) =>
    LoginScreen(auth: dependencies.auth);

Widget _inbox(
  BuildContext context,
  AppDependencies dependencies,
  Future<void> Function(String sessionId) onOpen,
) => InboxScreen(
  auth: dependencies.auth,
  inbox: dependencies.inbox,
  clock: dependencies.clock,
  onOpen: onOpen,
  unsentCount: () => dependencies.unsentCount,
  push: dependencies.push,
  sections: appSections(dependencies),
);

Widget _conversation(
  BuildContext context,
  AppDependencies dependencies,
  String sessionId,
) => ConversationScreen(
  sessionId: sessionId,
  auth: dependencies.auth,
  conversations: dependencies.conversations,
  outbox: dependencies.outbox,
  images: dependencies.images,
  zalo: dependencies.zalo,
  clock: dependencies.clock,
  reloads: dependencies.push?.reloads,
);

/// Gốc của app: chọn màn theo phiên đăng nhập.
class ChatBotMultiApp extends StatefulWidget {
  const ChatBotMultiApp({
    super.key,
    required this.dependencies,
    this.loginBuilder = _login,
    this.inboxBuilder = _inbox,
    this.conversationBuilder = _conversation,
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
  late final _push = PushNavigation(_auth, widget.dependencies.push);
  Object? _shell;
  late NavigatorObserver _observer;

  AuthRepository get _auth => widget.dependencies.auth;

  @override
  void initState() {
    super.initState();
    _push.start();
    _auth.addListener(_onAuthChanged);
    unawaited(_auth.restore());
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _push.dispose();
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
        unsentCount: () => widget.dependencies.unsentCount,
      ),
      SignedIn(:final user) => _InboxHost(
        dependencies: widget.dependencies,
        inboxBuilder: widget.inboxBuilder,
        conversationBuilder: widget.conversationBuilder,
        resumeSessionId: _open?.sessionId,
        target: _push.target,
        onOpened: (sessionId) =>
            _open = (userId: user.id, sessionId: sessionId),
        onClosed: () => _open = null,
      ),
    };
    final canView = state is SignedIn && state.user.canViewChats;
    // Đổi phiên hoặc mất quyền xem: bỏ mọi route và hộp thoại cũ.
    final shell = (_auth.epoch, canView);
    if (shell != _shell) {
      _shell = shell;
      _observer = _push.newObserver();
    }
    return _AppShell(key: ValueKey(shell), observer: _observer, home: home);
  }
}

/// Giữ hộp thư ở dưới, mở hội thoại chồng lên.
class _InboxHost extends StatefulWidget {
  const _InboxHost({
    required this.dependencies,
    required this.inboxBuilder,
    required this.conversationBuilder,
    required this.resumeSessionId,
    required this.target,
    required this.onOpened,
    required this.onClosed,
  });

  final AppDependencies dependencies;
  final InboxBuilder inboxBuilder;
  final ConversationBuilder conversationBuilder;
  final String? resumeSessionId;

  /// Hội thoại của thông báo vừa chạm.
  final ValueNotifier<String?> target;
  final ValueChanged<String> onOpened;
  final VoidCallback onClosed;

  @override
  State<_InboxHost> createState() => _InboxHostState();
}

class _InboxHostState extends State<_InboxHost> {
  /// Hội thoại đang mở; null khi đang ở hộp thư.
  ({String sessionId, Route<void> route})? _current;

  /// Xong khi màn trong [_current] đóng.
  Future<void> _closed = Future.value();

  @override
  void initState() {
    super.initState();
    widget.target.addListener(_openTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openTarget();
      final resume = widget.resumeSessionId;
      if (resume != null) unawaited(_open(resume));
    });
  }

  @override
  void dispose() {
    widget.target.removeListener(_openTarget);
    super.dispose();
  }

  Future<void> _open(String sessionId) async {
    // Chạm nhanh hai lần chỉ mở một màn.
    if (_current != null) return;
    _show(sessionId);
    // Chạm thông báo có thể thay bằng hội thoại khác: chờ tới khi về hộp thư.
    Future<void>? waited;
    while (!identical(waited, _closed)) {
      await (waited = _closed);
    }
  }

  /// Mở hội thoại của thông báo vừa chạm, bỏ hộp thoại và màn đang che.
  void _openTarget() {
    final sessionId = widget.target.value;
    if (sessionId == null) return;
    widget.target.value = null;
    final open = _current;
    final current = open != null && open.route.isActive ? open : null;
    Navigator.of(context).popUntil(
      (route) => current == null ? route.isFirst : route == current.route,
    );
    if (current?.sessionId == sessionId) {
      widget.dependencies.push?.requestReload();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      _show(sessionId, replace: current != null);
    }
  }

  void _show(String sessionId, {bool replace = false}) {
    final route = MaterialPageRoute<void>(
      settings: RouteSettings(arguments: ConversationPage(sessionId)),
      builder: (context) =>
          widget.conversationBuilder(context, widget.dependencies, sessionId),
    );
    _current = (sessionId: sessionId, route: route);
    widget.onOpened(sessionId);
    final navigator = Navigator.of(context);
    final popped = replace
        ? navigator.pushReplacement<void, void>(route)
        : navigator.push(route);
    _closed = popped.then((_) {
      // Hết phiên cũng gỡ màn này: khi đó giữ lại để mở tiếp sau đăng nhập.
      if (!mounted || _current?.route != route) return;
      _current = null;
      widget.onClosed();
    });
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

class _AppShell extends StatelessWidget {
  const _AppShell({super.key, this.observer, required this.home});
  final NavigatorObserver? observer;
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppStrings.appName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: ThemeMode.system,
    navigatorObservers: [?observer],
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
  const NoAccessScreen({super.key, required this.auth, this.unsentCount});
  final AuthRepository auth;

  /// Số tin sẽ mất nếu đăng xuất.
  final int Function()? unsentCount;

  @override
  Widget build(BuildContext context) => _MessageScreen(
    body: AppStrings.noAccess,
    action: FilledButton(
      onPressed: () => unawaited(
        confirmSignOut(context, auth, unsentCount: unsentCount?.call() ?? 0),
      ),
      child: const Text(AppStrings.signOut),
    ),
  );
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
///
/// [unsentCount] là số tin chưa gửi sẽ mất; lớn hơn 0 thì có cảnh báo.
Future<void> confirmSignOut(
  BuildContext context,
  AuthRepository auth, {
  int unsentCount = 0,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text(AppStrings.signOutTitle),
      content: Text(
        [
          if (unsentCount > 0) AppStrings.signOutUnsent(unsentCount),
          AppStrings.signOutBody,
        ].join('\n\n'),
      ),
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
