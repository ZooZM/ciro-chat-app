import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// "Close this session?" (FR-057). Resolves `true` when the driver closes.
Future<bool> showCloseSessionDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const CloseSessionDialog(),
  );
  return result ?? false;
}

class CloseSessionDialog extends StatelessWidget {
  const CloseSessionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('fuel.session.close_title'.tr()),
      content: Text('fuel.session.close_body'.tr()),
      actions: [
        TextButton(
          key: const ValueKey('keep-going'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('fuel.session.keep_going'.tr()),
        ),
        TextButton(
          key: const ValueKey('close-session'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('fuel.session.close_confirm'.tr()),
        ),
      ],
    );
  }
}
