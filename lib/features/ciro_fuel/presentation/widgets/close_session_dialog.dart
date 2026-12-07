import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// What the driver chose in the close dialog.
enum CloseChoice {
  /// Stay in the session.
  keepGoing,

  /// Leave; the session stays open for up to 30 minutes (FR-057).
  close,

  /// Give the session up on this phone. Nothing is charged; the server ends
  /// it after 30 idle minutes (API.md §9.1).
  cancelSession,
}

/// "Close this session?" (FR-057), with **Cancel session**.
Future<CloseChoice> showCloseSessionDialog(BuildContext context) async {
  final result = await showDialog<CloseChoice>(
    context: context,
    builder: (_) => const CloseSessionDialog(),
  );
  return result ?? CloseChoice.keepGoing;
}

class CloseSessionDialog extends StatelessWidget {
  const CloseSessionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('fuel.session.close_title'.tr()),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('fuel.session.close_body'.tr()),
          const SizedBox(height: 12),
          Text(
            'fuel.session_cancel.confirm_body'.tr(),
            key: const ValueKey('cancel-explain'),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('keep-going'),
          onPressed: () => Navigator.of(context).pop(CloseChoice.keepGoing),
          child: Text('fuel.session.keep_going'.tr()),
        ),
        TextButton(
          key: const ValueKey('close-session'),
          onPressed: () => Navigator.of(context).pop(CloseChoice.close),
          child: Text('fuel.session.close_confirm'.tr()),
        ),
        TextButton(
          key: const ValueKey('cancel-session'),
          onPressed: () => Navigator.of(context).pop(CloseChoice.cancelSession),
          child: Text('fuel.session_cancel.action'.tr()),
        ),
      ],
    );
  }
}
