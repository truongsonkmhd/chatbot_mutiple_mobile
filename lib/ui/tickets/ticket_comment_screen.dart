import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../common/section_views.dart';
import 'ticket_view_model.dart';
import 'ticket_widgets.dart';

/// Viết ghi chú nội bộ hoặc tin cho khách. Hai loại là hai màn riêng, khác
/// màu và khác nút, để không gửi nhầm. Trả true khi đã gửi.
class TicketCommentScreen extends StatefulWidget {
  const TicketCommentScreen(
    this.viewModel, {
    super.key,
    required this.internal,
  });

  final TicketViewModel viewModel;
  final bool internal;

  @override
  State<TicketCommentScreen> createState() => _TicketCommentScreenState();
}

class _TicketCommentScreenState extends State<TicketCommentScreen> {
  late final _body = TextEditingController(
    text: widget.viewModel.draft(internal: widget.internal),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final body = _body.text.trim();
    if (body.isEmpty) {
      setState(() => _error = TicketStrings.commentRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    if (!widget.internal) {
      final confirmed = await confirmTicket(
        context,
        title: TicketStrings.confirmSend,
        body: body,
        confirm: TicketStrings.sendToCustomer,
      );
      if (!mounted) return;
      if (!confirmed) {
        setState(() => _busy = false);
        return;
      }
    }
    final error = await widget.viewModel.sendComment(internal: widget.internal);
    if (!mounted) return;
    if (error == null) {
      // Chạm thông báo có thể đã đóng màn này trong lúc gửi.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() {
      _busy = false;
      _error = error.isEmpty ? null : error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final internal = widget.internal;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            internal ? TicketStrings.writeNote : TicketStrings.writeCustomer,
          ),
        ),
        body: SafeArea(
          child: ContentWidth(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: internal ? colors.noteBackground : colors.teamBubble,
                    border: Border.all(
                      color: internal
                          ? colors.noteBorder
                          : colors.teamBubbleBorder,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.bubble),
                  ),
                  child: Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Icon(internal ? Icons.lock_outline : Icons.send_outlined),
                      Expanded(
                        child: Text(
                          internal
                              ? TicketStrings.notePrivate
                              : TicketStrings.customerPublic,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Semantics(
                  label: internal
                      ? TicketStrings.writeNote
                      : TicketStrings.writeCustomer,
                  child: TextField(
                    controller: _body,
                    readOnly: _busy,
                    autofocus: true,
                    minLines: 4,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (text) =>
                        widget.viewModel.setDraft(text, internal: internal),
                    decoration: InputDecoration(
                      hintText: internal
                          ? TicketStrings.noteHint
                          : TicketStrings.customerHint,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_error case final error?) ...[
                  FormError(error),
                  const SizedBox(height: AppSpacing.lg),
                ],
                FilledButton(
                  onPressed: _busy ? null : () => unawaited(_send()),
                  child: Text(
                    _busy
                        ? internal
                              ? TicketStrings.saving
                              : TicketStrings.sending
                        : internal
                        ? TicketStrings.saveNote
                        : TicketStrings.sendToCustomer,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
