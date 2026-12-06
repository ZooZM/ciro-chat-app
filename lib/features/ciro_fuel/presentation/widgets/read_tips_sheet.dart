import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Which step is asking for tips: the pump never offers a skip.
enum TipsStep { dashboard, pump }

/// Shown when a read times out (FR-026). One attempt: tips and Rescan. Three
/// or more: "Can't read", and on dashboard steps the owner can be asked or the
/// step skipped. There is never a manual-entry control.
class ReadTipsSheet extends StatelessWidget {
  const ReadTipsSheet({
    super.key,
    required this.attempts,
    required this.step,
    required this.onRescan,
    this.canAskOwner = false,
    this.onAskOwner,
    this.onSkip,
  });

  final int attempts;
  final TipsStep step;
  final bool canAskOwner;
  final VoidCallback onRescan;
  final VoidCallback? onAskOwner;

  /// Dashboard steps only.
  final VoidCallback? onSkip;

  bool get _cantRead => attempts >= 3;

  @override
  Widget build(BuildContext context) {
    final dashboard = step == TipsStep.dashboard;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _cantRead
                    ? 'fuel.tips.cant_read_title'.tr()
                    : 'fuel.tips.title'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_cantRead) ...[
                const SizedBox(height: 6),
                Text(
                  'fuel.tips.cant_read_body'.tr(),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
              const SizedBox(height: 12),
              _Tip(Icons.zoom_in, 'fuel.tips.closer'.tr()),
              _Tip(Icons.light_mode_outlined, 'fuel.tips.glare'.tr()),
              _Tip(Icons.flashlight_on_outlined, 'fuel.tips.torch'.tr()),
              _Tip(Icons.pan_tool_outlined, 'fuel.tips.steady'.tr()),
              if (_cantRead && !dashboard) ...[
                const SizedBox(height: 8),
                Text(
                  'fuel.tips.pump_other_way'.tr(),
                  key: const ValueKey('pump-other-way'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('rescan'),
                onPressed: onRescan,
                child: Text('fuel.tips.rescan'.tr()),
              ),
              if (_cantRead && dashboard) ...[
                if (canAskOwner && onAskOwner != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const ValueKey('ask-owner'),
                    onPressed: onAskOwner,
                    child: Text('fuel.tips.ask_owner'.tr()),
                  ),
                ],
                if (onSkip != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    key: const ValueKey('skip'),
                    onPressed: onSkip,
                    child: Text('fuel.tips.skip_step'.tr()),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
