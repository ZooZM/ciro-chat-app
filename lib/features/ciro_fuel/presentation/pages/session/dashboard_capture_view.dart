import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/car.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/readings.dart';
import '../../../domain/entities/station.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/dashboard_capture_cubit.dart';
import '../../bloc/capture_state.dart';
import '../../widgets/gauge_picker.dart';
import '../../widgets/locked_values_panel.dart';
import '../../widgets/pump_warning_list.dart';
import '../../widgets/read_tips_sheet.dart';
import 'capture_screen.dart';

/// Step 1 (dashboard before, with the tank level) and step 3 (dashboard
/// after): scan the odometer and D.T.E. (design/screens.md §8, R-2, R-6).
/// The cubit comes from the session host.
class DashboardCaptureView extends StatelessWidget {
  const DashboardCaptureView({
    super.key,
    required this.mode,
    this.onClose,
    this.onSkip,
    this.onAskOwner,
    this.previewBuilder,
    this.capacityMl,
    this.askTankLevel,
    this.car,
    this.station,
  });

  final DashboardCaptureMode mode;
  final VoidCallback? onClose;
  final VoidCallback? onSkip;
  final VoidCallback? onAskOwner;

  /// The car's tank, for the gauge picker.
  final int? capacityMl;

  /// Shows the gauge picker: always at step 1; at step 3 only when this
  /// phone has no level from step 1. `null` means "as the mode says".
  final bool? askTankLevel;

  /// Shown as rows of the review sheet when known.
  final Car? car;
  final Station? station;
  final Widget Function(BuildContext, DashboardCaptureCubit)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    final before = mode == DashboardCaptureMode.before;
    return CaptureScreen<DashboardCaptureCubit, DashboardReading>(
      title: before
          ? 'fuel.capture.dashboard_before_title'.tr()
          : 'fuel.capture.dashboard_after_title'.tr(),
      step: before ? 1 : 3,
      box: GuideBox.dashboard,
      fields: const [ScanField.odometer, ScanField.dte],
      hint: 'fuel.capture.hint_dashboard'.tr(),
      tipsStep: TipsStep.dashboard,
      onClose: onClose,
      onSkip: onSkip,
      onAskOwner: onAskOwner,
      previewBuilder: previewBuilder,
      lockedBuilder: (context, locked) {
        final cubit = context.read<DashboardCaptureCubit>();
        final submit = locked.submit;
        final askGauge = (askTankLevel ?? before) && !locked.stepSent;
        final needsGauge = askGauge && locked.gauge == null;
        return LockedValuesPanel.dashboard(
          dashboardReading: locked.reading,
          evidencePath: locked.evidence.filePath,
          capturedAt: locked.evidence.capturedAt,
          warnings: locked.warnings,
          car: car,
          station: station,
          onRescan: cubit.rescan,
          onContinue: needsGauge ? null : cubit.submit,
          sending: submit is SubmitSending,
          error: submit is SubmitFailed ? submit.code : null,
          continueLabel: locked.stepSent ? 'fuel.capture.finish'.tr() : null,
          hideRescan: locked.stepSent,
          slots: [
            PumpWarningList(warnings: locked.warnings),
            if (askGauge)
              GaugePicker(
                capacityMl: capacityMl,
                selected: locked.gauge,
                onPick: cubit.pickGauge,
                beforeFueling: !before,
              ),
          ],
        );
      },
    );
  }
}
