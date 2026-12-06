import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/readings.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/pump_capture_cubit.dart';
import '../../widgets/locked_values_panel.dart';
import '../../widgets/read_tips_sheet.dart';
import 'capture_screen.dart';

/// Step 3b: scan liters, price and total on the pump display.
class PumpCaptureView extends StatelessWidget {
  const PumpCaptureView({super.key, this.onClose, this.previewBuilder});

  final VoidCallback? onClose;
  final Widget Function(BuildContext, PumpCaptureCubit)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    return CaptureScreen<PumpCaptureCubit, PumpReading>(
      title: 'fuel.capture.pump_title'.tr(),
      step: 3,
      box: GuideBox.pump,
      fields: const [ScanField.liters, ScanField.unitPrice, ScanField.total],
      hint: 'fuel.capture.hint_pump'.tr(),
      tipsStep: TipsStep.pump,
      onClose: onClose,
      previewBuilder: previewBuilder,
      lockedBuilder: (context, locked) {
        final cubit = context.read<PumpCaptureCubit>();
        return LockedValuesPanel.pump(
          pumpReading: locked.reading,
          carFuelType: locked.carFuelType,
          evidencePath: locked.evidence.filePath,
          onRescan: cubit.rescan,
          onContinue: cubit.submit,
        );
      },
    );
  }
}
