import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Giữ nội dung không quá rộng trên màn lớn.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
      child: child,
    ),
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.lg,
        children: [
          const CircularProgressIndicator(),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

/// Câu báo giữa màn. Luôn kéo được để còn làm mới.
class MessageView extends StatelessWidget {
  const MessageView(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight,
          minWidth: constraints.maxWidth,
        ),
        child: MessageBody(text, action: action, onAction: onAction),
      ),
    ),
  );
}

/// Phần chữ và nút của [MessageView], để đặt vào khung cuộn có sẵn.
class MessageBody extends StatelessWidget {
  const MessageBody(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.lg,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ),
        if (action case final action?)
          FilledButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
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
}

/// Một hàng lựa chọn, cuộn ngang khi không đủ chỗ.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Chữ to thì chip cao hơn vùng chạm, hai hàng sẽ dính nhau.
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 2,
      ),
      child: Row(spacing: AppSpacing.sm, children: children),
    ),
  );
}

/// Lỗi trong biểu mẫu, đọc lên ngay khi hiện.
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.error),
    ),
  );
}

void showSnack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
