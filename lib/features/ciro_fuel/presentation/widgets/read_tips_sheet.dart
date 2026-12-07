import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'fuel_style.dart';
import 'icon_box.dart';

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
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: const BoxDecoration(
        color: FuelColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_cantRead) ...[
                const SizedBox(height: 6),
                Text(
                  'fuel.tips.cant_read_body'.tr(),
                  style: const TextStyle(color: FuelColors.textSecondary),
                ),
              ],
              const SizedBox(height: 14),
              const ReadTipsList(),
              if (_cantRead && !dashboard) ...[
                const SizedBox(height: 8),
                Text(
                  'fuel.tips.pump_other_way'.tr(),
                  key: const ValueKey('pump-other-way'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: FuelColors.textPrimary,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const ValueKey('rescan'),
                onPressed: onRescan,
                icon: const Icon(Icons.refresh_rounded),
                label: Text('fuel.tips.rescan'.tr()),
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

/// The four reading tips in one card. Also opened from the camera's (i)
/// button.
class ReadTipsList extends StatelessWidget {
  const ReadTipsList({super.key});

  @override
  Widget build(BuildContext context) {
    final tips = [
      (Icons.zoom_in_rounded, 'fuel.tips.closer'.tr()),
      (Icons.light_mode_outlined, 'fuel.tips.glare'.tr()),
      (Icons.flashlight_on_outlined, 'fuel.tips.torch'.tr()),
      (Icons.pan_tool_outlined, 'fuel.tips.steady'.tr()),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: fuelCardDecoration(radius: FuelRadius.tile),
      child: Column(
        children: [
          for (final (icon, text) in tips) _Tip(icon, text),
        ],
      ),
    );
  }
}

/// The tips as a sheet over the camera, from the (i) button.
Future<void> showReadTips(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: FuelColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      key: const ValueKey('tips-info'),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'fuel.tips.title'.tr(),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          const ReadTipsList(),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('fuel.common.done'.tr()),
          ),
        ],
      ),
    ),
  ),
);

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        IconBox(icon, size: 40, radius: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
