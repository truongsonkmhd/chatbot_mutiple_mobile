import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../models/ticket.dart';
import '../common/section_views.dart';
import 'ticket_view_model.dart';
import 'ticket_widgets.dart';

/// Chọn kết quả và lời nhắn khách. Trả true khi đã giải quyết.
class TicketResolveScreen extends StatefulWidget {
  const TicketResolveScreen(this.viewModel, {super.key});

  final TicketViewModel viewModel;

  @override
  State<TicketResolveScreen> createState() => _TicketResolveScreenState();
}

class _TicketResolveScreenState extends State<TicketResolveScreen> {
  final _message = TextEditingController();
  TicketOutcome _outcome = TicketOutcome.fixed;
  bool _busy = false;
  String? _error;

  late final bool _notifies =
      widget.viewModel.detail?.canNotifyCustomer ?? false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final message = _message.text.trim();
    if (_notifies) {
      final confirmed = await confirmTicket(
        context,
        title: TicketStrings.confirmResolve,
        body: [
          TicketStrings.confirmResolvePlain,
          if (message.isNotEmpty) message,
        ].join('\n\n'),
        confirm: TicketStrings.resolveAndNotify,
      );
      if (!mounted) return;
      if (!confirmed) {
        setState(() => _busy = false);
        return;
      }
    }
    final error = await widget.viewModel.resolve(_outcome, message);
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

  Future<void> _leave() async {
    if (_busy) return;
    if (await confirmDiscard(context) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _message,
    builder: (context, form) => PopScope(
      canPop: !_busy && _message.text.trim().isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(TicketStrings.resolveTitle)),
        body: SafeArea(child: ContentWidth(child: _form())),
      ),
    ),
  );

  Widget _form() => ListView(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
    children: [
      const SectionHeading(TicketStrings.outcome),
      RadioGroup<TicketOutcome>(
        groupValue: _outcome,
        onChanged: (outcome) {
          if (!_busy && outcome != null) setState(() => _outcome = outcome);
        },
        child: Column(
          children: [
            for (final outcome in TicketOutcome.values)
              RadioListTile(
                value: outcome,
                title: Text(TicketStrings.outcomeLabel(outcome)),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            Text(
              _notifies
                  ? TicketStrings.resolveNotifies
                  : TicketStrings.resolveSilent,
            ),
            if (_notifies)
              TextField(
                controller: _message,
                readOnly: _busy,
                minLines: 3,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: TicketStrings.messageToCustomer,
                  helperText: TicketStrings.messageToCustomerHint,
                  helperMaxLines: 4,
                ),
              ),
            if (_error case final error?) FormError(error),
            FilledButton(
              onPressed: _busy ? null : () => unawaited(_submit()),
              child: Text(
                _busy
                    ? TicketStrings.resolving
                    : _notifies
                    ? TicketStrings.resolveAndNotify
                    : TicketStrings.resolve,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
