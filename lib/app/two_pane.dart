import 'dart:ui' show FlutterView;

import 'package:flutter/material.dart';

import '../ui/inbox/open_conversation.dart';
import 'theme.dart';
import 'two_pane_strings.dart';

/// Đủ rộng cho danh sách và hội thoại nằm cạnh nhau.
bool isTwoPane(FlutterView view) =>
    view.physicalSize.width / view.devicePixelRatio >= AppSizes.twoPaneWidth;

/// Route của một hội thoại. Ở màn rộng nó chỉ chiếm cột phải và để danh sách
/// bên dưới vẫn thấy, vẫn chạm được.
///
/// Đổi qua lại giữa hai kiểu không dựng lại nội dung, nên xoay máy vẫn còn chữ
/// đang gõ, ảnh đang chọn và chỗ đang đọc.
class ConversationRoute extends PageRoute<void>
    with MaterialRouteTransitionMixin<void> {
  ConversationRoute({
    required super.settings,
    required bool paned,
    required this.builder,
  }) : _paned = ValueNotifier(paned);

  final WidgetBuilder builder;
  final ValueNotifier<bool> _paned;

  @override
  bool get maintainState => true;

  @override
  Widget buildContent(BuildContext context) => ListenableBuilder(
    listenable: _paned,
    builder: (context, _) => _DetailPane(
      paned: paned,
      child: Builder(builder: builder),
    ),
  );

  bool get paned => _paned.value;

  /// Không gọi khi đang build. [below] là màn nằm ngay dưới.
  void setPaned(bool paned, {required Route<Object?>? below}) {
    if (paned == _paned.value) return;
    _paned.value = paned;
    if (!isActive) return;
    // Mục đầu mang cờ "che hết phía dưới"; lúc đang chuyển cảnh thì chưa che.
    overlayEntries.first.opaque = opaque && (animation?.isCompleted ?? false);
    changedInternalState();
    // Màn dưới tính lại xem có phải dịch đi như khi bị che không.
    below?.didChangeNext(this);
  }

  @override
  bool get opaque => !paned;

  @override
  bool canTransitionFrom(TransitionRoute<Object?> previousRoute) =>
      !paned && super.canTransitionFrom(previousRoute);

  @override
  Widget buildModalBarrier() =>
      paned ? const SizedBox.shrink() : super.buildModalBarrier();

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => paned
      ? FadeTransition(opacity: animation, child: child)
      : super.buildTransitions(context, animation, secondaryAnimation, child);

  @override
  void dispose() {
    _paned.dispose();
    super.dispose();
  }
}

/// Cùng một khung ở cả hai kiểu, để [child] không bị dựng lại.
class _DetailPane extends StatelessWidget {
  const _DetailPane({required this.paned, required this.child});

  final bool paned;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(left: paned ? _detailLeft(media) : 0),
      child: MediaQuery(
        data: paned
            ? media
                  .removePadding(removeLeft: true)
                  .copyWith(
                    size: Size(
                      media.size.width - _detailLeft(media),
                      media.size.height,
                    ),
                  )
            : media,
        child: child,
      ),
    );
  }
}

const _dividerWidth = 1.0;

/// Cột danh sách rộng thêm phần bị tai thỏ che.
double _listWidth(MediaQueryData media) =>
    AppSizes.listPaneWidth + media.padding.left;

double _detailLeft(MediaQueryData media) => _listWidth(media) + _dividerWidth;

/// Màn gốc: hộp thư, và ở màn rộng thì thêm cột phải còn trống.
class ListPane extends StatelessWidget {
  const ListPane({
    super.key,
    required this.paned,
    required this.openSessionId,
    required this.child,
  });

  final bool paned;

  /// Hội thoại đang nằm ở cột phải.
  final String? openSessionId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: paned ? _listWidth(media) : media.size.width,
          child: MediaQuery(
            data: paned
                ? media
                      .removePadding(removeRight: true)
                      .copyWith(
                        size: Size(_listWidth(media), media.size.height),
                      )
                : media,
            child: OpenConversation(
              sessionId: paned ? openSessionId : null,
              child: child,
            ),
          ),
        ),
        if (paned)
          Positioned(
            left: _listWidth(media),
            top: 0,
            right: 0,
            bottom: 0,
            // Nền cho đường kẻ, vốn trong suốt.
            child: Material(
              child: Row(
                children: [
                  const VerticalDivider(width: _dividerWidth),
                  Expanded(
                    // Hội thoại che lên trên: không để máy đọc đọc phần này.
                    child: openSessionId == null
                        ? const _NothingOpen()
                        : const SizedBox.expand(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _NothingOpen extends StatelessWidget {
  const _NothingOpen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Material(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: MergeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.sm,
                children: [
                  Icon(Icons.forum_outlined, size: 48, color: muted),
                  Text(
                    TwoPaneStrings.nothingOpen,
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    TwoPaneStrings.howToOpen,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
