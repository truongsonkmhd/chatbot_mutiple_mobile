import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import 'conversation_view_model.dart';

/// Tấm viết ghi chú nội bộ, tách hẳn ô trả lời khách. true nếu đã lưu.
Future<bool> showNoteSheet(
  BuildContext context, {
  required String draft,
  required ValueChanged<String> onChanged,
  required Future<NoteResult> Function(String text) onSave,
  required ValueGetter<bool> isUnsure,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Kéo xuống bỏ qua PopScope nên sẽ đóng được cả khi đang lưu.
    enableDrag: false,
    backgroundColor: Color.alphaBlend(
      AppColors.of(context).noteBackground,
      Theme.of(context).colorScheme.surface,
    ),
    builder: (_) => _NoteSheet(
      draft: draft,
      onChanged: onChanged,
      onSave: onSave,
      isUnsure: isUnsure,
    ),
  );
  return saved ?? false;
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({
    required this.draft,
    required this.onChanged,
    required this.onSave,
    required this.isUnsure,
  });

  final String draft;
  final ValueChanged<String> onChanged;
  final Future<NoteResult> Function(String text) onSave;

  /// Nháp có thể đã được lưu: nhắc xem lại cho tới khi lưu xong.
  final ValueGetter<bool> isUnsure;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  /// Còn ít chỗ hơn mức này thì ô bắt đầu từ một dòng.
  static const _shortHeight = 400.0;

  late final _controller = TextEditingController(text: widget.draft);
  final _statusKey = GlobalKey();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    _showStatus();
    final result = await widget.onSave(_controller.text);
    if (!mounted) return;
    if (result.saved) {
      // Chạm thông báo có thể đã đóng tấm này trong lúc lưu.
      if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = result.error;
    });
    _showStatus();
  }

  /// Chữ dài thì dòng trạng thái có thể đang nằm ngoài khung nhìn.
  void _showStatus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final status = _statusKey.currentContext;
    if (status != null) unawaited(Scrollable.ensureVisible(status));
  });

  String? get _status {
    if (_saving) return AppStrings.savingNote;
    final lines = {
      ?_error,
      if (widget.isUnsure()) AppStrings.noteOutcomeUnknown,
    };
    return lines.isEmpty ? null : lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final short = MediaQuery.sizeOf(context).height - keyboard < _shortHeight;
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SafeArea(
          top: false,
          child: ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) {
              final length = value.text.trim().runes.length;
              final status = _status;
              final tooLong = length > AppStrings.noteMaxLength;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(theme, canSave: length > 0 && !tooLong),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        0,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.sm,
                        children: [
                          Text(
                            AppStrings.notePrivate,
                            style: theme.textTheme.bodyMedium,
                          ),
                          if (status != null)
                            Semantics(
                              key: _statusKey,
                              container: true,
                              liveRegion: true,
                              child: Text(
                                status,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: _saving
                                      ? null
                                      : theme.colorScheme.error,
                                ),
                              ),
                            ),
                          _field(short: short),
                          Text(
                            '$length/${AppStrings.noteMaxLength}',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: tooLong ? theme.colorScheme.error : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, {required bool canSave}) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xs),
    child: Row(
      spacing: AppSpacing.xs,
      children: [
        IconButton(
          tooltip: AppStrings.closeNote,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(AppSizes.minTouch),
          ),
          onPressed: _saving
              ? null
              : () => unawaited(Navigator.of(context).maybePop()),
          icon: const Icon(Icons.close),
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              AppStrings.internalNote,
              style: theme.textTheme.titleMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(64, AppSizes.minTouch),
          ),
          onPressed: canSave && !_saving ? () => unawaited(_save()) : null,
          child: const Text(AppStrings.saveNote),
        ),
      ],
    ),
  );

  Widget _field({required bool short}) => Semantics(
    label: AppStrings.internalNote,
    child: TextField(
      controller: _controller,
      autofocus: true,
      readOnly: _saving,
      onChanged: widget.onChanged,
      minLines: short ? 1 : 4,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: AppStrings.noteHint,
        constraints: BoxConstraints(minHeight: AppSizes.minTouch),
      ),
    ),
  );
}
