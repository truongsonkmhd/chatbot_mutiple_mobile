import 'package:flutter/widgets.dart';

/// Hội thoại đang mở ở cột bên cạnh danh sách, để danh sách tô dòng đó.
class OpenConversation extends InheritedWidget {
  const OpenConversation({
    super.key,
    required this.sessionId,
    required super.child,
  });

  /// null khi chưa mở, hoặc khi hội thoại che cả danh sách.
  final String? sessionId;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OpenConversation>()?.sessionId;

  @override
  bool updateShouldNotify(OpenConversation old) => sessionId != old.sessionId;
}
