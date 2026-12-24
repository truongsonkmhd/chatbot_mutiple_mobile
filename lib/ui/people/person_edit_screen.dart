import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/people_strings.dart';
import '../../app/theme.dart';
import '../common/section_views.dart';
import 'person_view_model.dart';

/// Sửa tên và số điện thoại. Trả true khi đã lưu.
class PersonEditScreen extends StatefulWidget {
  const PersonEditScreen(this.viewModel, {super.key});

  final PersonViewModel viewModel;

  @override
  State<PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends State<PersonEditScreen> {
  late final _name = TextEditingController(text: widget.viewModel.person?.name);
  late final _phone = TextEditingController(
    text: widget.viewModel.person?.phone,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.viewModel.save(
      name: _name.text,
      phone: _phone.text,
    );
    if (!mounted || error == '') return;
    if (error == null) {
      // Chạm thông báo có thể đã đóng màn này trong lúc lưu.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(title: const Text(PeopleStrings.editTitle)),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              TextField(
                controller: _name,
                readOnly: _saving,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: PeopleStrings.name,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _phone,
                readOnly: _saving,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_save()),
                decoration: const InputDecoration(
                  labelText: PeopleStrings.phone,
                  helperText: PeopleStrings.phoneHelp,
                  helperMaxLines: 4,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_error case final error?) ...[
                FormError(error),
                const SizedBox(height: AppSpacing.lg),
              ],
              FilledButton(
                onPressed: _saving ? null : () => unawaited(_save()),
                child: Text(
                  _saving ? PeopleStrings.saving : PeopleStrings.save,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
