import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// Title, step label, torch and Close, in white on the dark camera view.
/// Close sits at the start side and the torch at the end side, as in the real
/// UI's camera screens.
class CameraHeader extends StatelessWidget {
  const CameraHeader({
    super.key,
    required this.title,
    this.stepLabel,
    this.torchOn = false,
    this.onTorch,
    this.onClose,
  });

  final String title;
  final String? stepLabel;
  final bool torchOn;

  /// `null` hides the torch (only offered while scanning).
  final VoidCallback? onTorch;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          _SquareButton(
            icon: Icons.close_rounded,
            tooltip: 'fuel.common.close'.tr(),
            onTap: onClose,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 8)],
                  ),
                ),
                if (stepLabel != null)
                  Text(
                    stepLabel!,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      shadows: [Shadow(color: Colors.black45, blurRadius: 8)],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          onTorch == null
              ? const SizedBox(width: 52, height: 52)
              : _SquareButton(
                  key: const ValueKey('torch'),
                  icon: torchOn ? Icons.flash_on : Icons.flash_off,
                  tooltip: torchOn
                      ? 'fuel.capture.torch_on'.tr()
                      : 'fuel.capture.torch_off'.tr(),
                  onTap: onTorch,
                ),
        ],
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(FuelRadius.button),
    );
    return Tooltip(
      message: tooltip,
      child: Material(
        color: FuelColors.cameraButton,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icon, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}
