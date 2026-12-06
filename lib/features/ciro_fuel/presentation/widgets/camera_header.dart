import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// Title, step label, torch and Close, in white on the dark camera view.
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          _CircleButton(
            icon: Icons.close,
            tooltip: 'fuel.common.close'.tr(),
            onTap: onClose,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (stepLabel != null)
                  Text(
                    stepLabel!,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
              ],
            ),
          ),
          onTorch == null
              ? const SizedBox(width: 44, height: 44)
              : _CircleButton(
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

class _CircleButton extends StatelessWidget {
  const _CircleButton({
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
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black38,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}
