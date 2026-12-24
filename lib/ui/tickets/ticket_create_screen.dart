import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../models/ticket.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/ticket_repository.dart';
import '../common/section_views.dart';
import 'ticket_create_view_model.dart';
import 'ticket_widgets.dart';

/// Tạo phiếu; có [sessionId] thì soạn sẵn từ hội thoại đó và gắn phiếu vào
/// hội thoại. Trả mã phiếu cần mở: phiếu vừa tạo, hoặc phiếu hội thoại đã có.
class TicketCreateScreen extends StatefulWidget {
  const TicketCreateScreen({
    super.key,
    required this.auth,
    required this.tickets,
    this.sessionId,
  });

  final AuthRepository auth;
  final TicketRepository tickets;
  final String? sessionId;

  @override
  State<TicketCreateScreen> createState() => _TicketCreateScreenState();
}

class _TicketCreateScreenState extends State<TicketCreateScreen> {
  late final _viewModel = TicketCreateViewModel(
    tickets: widget.tickets,
    userId: switch (widget.auth.state) {
      SignedIn(:final user) => user.id,
      _ => '',
    },
    sessionId: widget.sessionId,
  );
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _email = TextEditingController();
  final _name = TextEditingController();
  TicketPriority _priority = TicketPriority.medium;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    for (final field in [_title, _description, _email, _name]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _prepare() async {
    await _viewModel.prepare();
    if (!mounted) return;
    if (_viewModel.suggestion case final suggestion?) {
      _title.text = suggestion.title;
      _description.text = suggestion.description;
    }
  }

  /// Có chữ người dùng tự gõ; bản soạn sẵn thì soạn lại được.
  bool get _typed {
    final suggestion = _viewModel.suggestion;
    bool changed(TextEditingController field, String? from) {
      final text = field.text.trim();
      return text.isNotEmpty && text != from?.trim();
    }

    return changed(_title, suggestion?.title) ||
        changed(_description, suggestion?.description) ||
        changed(_email, null) ||
        changed(_name, null);
  }

  static String? _optional(TextEditingController field) {
    final text = field.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final draft = (
      title: _title.text.trim(),
      description: _description.text.trim(),
      priority: _priority,
      sessionId: widget.sessionId,
      customerEmail: _optional(_email),
      customerName: _optional(_name),
    );
    final wrong = TicketCreateViewModel.check(draft);
    setState(() {
      _busy = wrong == null;
      _error = wrong;
    });
    if (wrong != null) return;
    if (draft.sessionId != null || draft.customerEmail != null) {
      final confirmed = await confirmTicket(
        context,
        title: TicketStrings.confirmCreate,
        body: draft.sessionId != null
            ? TicketStrings.conversationNotified
            : TicketStrings.emailNotified,
        confirm: TicketStrings.create,
      );
      if (!mounted) return;
      if (!confirmed) {
        setState(() => _busy = false);
        return;
      }
    }
    final (:ticket, :error) = await _viewModel.submit(draft);
    if (!mounted) return;
    if (ticket != null) {
      // Chạm thông báo có thể đã đóng màn này trong lúc gửi.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        showSnack(context, TicketStrings.created(ticket.code));
        Navigator.of(context).pop(ticket.id);
      }
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (await confirmDiscard(context) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _viewModel,
      _title,
      _description,
      _email,
      _name,
    ]),
    builder: (context, _) => PopScope(
      canPop: !_busy && !_typed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(TicketStrings.create)),
        body: SafeArea(child: ContentWidth(child: _body())),
      ),
    ),
  );

  Widget _body() {
    if (_viewModel.preparing) return const LoadingView(TicketStrings.drafting);
    if (_viewModel.problem case final problem?) {
      return MessageView(
        ticketProblemText(problem, TicketStrings.existingFailed),
        action: AppStrings.retry,
        onAction: () => unawaited(_prepare()),
      );
    }
    if (_viewModel.existing case final existing?) {
      return MessageView(
        TicketStrings.existing(existing.code),
        action: TicketStrings.openTicket,
        onAction: () => Navigator.of(context).pop(existing.id),
      );
    }
    final fromSession = widget.sessionId != null;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            if (fromSession)
              Text(
                _viewModel.suggestion == null
                    ? TicketStrings.draftFailed
                    : TicketStrings.drafted,
              ),
            _field(
              _title,
              TicketStrings.fieldTitle,
              hint: TicketStrings.fieldTitleHint,
              lines: null,
              keyboard: TextInputType.text,
              action: TextInputAction.next,
            ),
            _field(
              _description,
              TicketStrings.description,
              hint: TicketStrings.fieldDescriptionHint,
              minLines: 4,
              lines: null,
              keyboard: TextInputType.multiline,
            ),
            _priorities(),
            if (!fromSession) ...[
              _field(
                _email,
                TicketStrings.customerEmail,
                help: TicketStrings.customerEmailHelp,
                keyboard: TextInputType.emailAddress,
                action: TextInputAction.next,
              ),
              _field(
                _name,
                TicketStrings.customerName,
                keyboard: TextInputType.name,
              ),
            ] else
              const Text(TicketStrings.conversationNotified),
            if (_error case final error?) FormError(error),
            FilledButton(
              onPressed: _busy ? null : () => unawaited(_submit()),
              child: Text(
                _busy ? TicketStrings.creating : TicketStrings.create,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    String? help,
    int? minLines,
    int? lines = 1,
    required TextInputType keyboard,
    TextInputAction? action,
  }) => TextField(
    controller: controller,
    readOnly: _busy,
    minLines: minLines,
    maxLines: lines,
    keyboardType: keyboard,
    textInputAction: action,
    autocorrect: keyboard != TextInputType.emailAddress,
    textCapitalization: switch (keyboard) {
      TextInputType.emailAddress => TextCapitalization.none,
      TextInputType.name => TextCapitalization.words,
      _ => TextCapitalization.sentences,
    },
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      hintMaxLines: 3,
      helperText: help,
      helperMaxLines: 4,
    ),
  );

  Widget _priorities() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        TicketStrings.priority,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final priority in TicketPriority.choices)
            ChoiceChip(
              // Dấu tích sẽ đè lên biểu tượng.
              showCheckmark: false,
              avatar: Icon(ticketPriorityIcon(priority), size: 18),
              label: Text(TicketStrings.priorityLabel(priority)),
              selected: priority == _priority,
              onSelected: _busy
                  ? null
                  : (_) => setState(() => _priority = priority),
            ),
        ],
      ),
    ],
  );
}
