import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';

/// Asks how many questions the homework should have.
Future<int?> showHomeworkTargetCountDialog(
  BuildContext context, {
  required int initialCount,
}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _TargetCountDialog(initialCount: initialCount),
    );

class _TargetCountDialog extends StatefulWidget {
  const _TargetCountDialog({required this.initialCount});

  final int initialCount;

  @override
  State<_TargetCountDialog> createState() => _TargetCountDialogState();
}

class _TargetCountDialogState extends State<_TargetCountDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.initialCount}');

  int? get _value {
    final value = int.tryParse(_controller.text);
    return value == null || value <= 0 ? null : value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.homeworkQuestionCount),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final option in const [10, 20, 30, 40, 50])
                ChoiceChip(
                  label: Text('$option'),
                  showCheckmark: false,
                  selected: _value == option,
                  onSelected: (_) =>
                      setState(() => _controller.text = '$option'),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.settingsCancel),
        ),
        FilledButton(
          onPressed:
              _value == null ? null : () => Navigator.pop(context, _value),
          child: Text(l10n.hwPickDone),
        ),
      ],
    );
  }
}
