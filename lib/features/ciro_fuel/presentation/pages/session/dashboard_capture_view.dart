import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/readings.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/dashboard_capture_cubit.dart';
import '../../bloc/capture_state.dart';
import '../../widgets/gauge_picker.dart';
import '../../widgets/locked_values_panel.dart';
import '../../widgets/pump_warning_list.dart';
import '../../widgets/read_tips_sheet.dart';
import 'capture_screen.dart';

/// Step 2 (dashboard before) and step 4 (dashboard after): scan the odometer
/// and D.T.E. The cubit comes from the session host.
class DashboardCaptureView extends StatelessWidget {
  const DashboardCaptureView({
    super.key,
    required this.mode,
    this.onClose,
    this.onSkip,
    this.onAskOwner,
    this.previewBuilder,
    this.capacityMl,
  });

  final DashboardCaptureMode mode;
  final VoidCallback? onClose;
  final VoidCallback? onSkip;
  final VoidCallback? onAskOwner;

  /// The car's tank, for the gauge picker (dashboard-after).
  final int? capacityMl;
  final Widget Function(BuildContext, DashboardCaptureCubit)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    final before = mode == DashboardCaptureMode.before;
    return CaptureScreen<DashboardCaptureCubit, DashboardReading>(
      title: before
          ? 'fuel.capture.dashboard_before_title'.tr()
          : 'fuel.capture.dashboard_after_title'.tr(),
      step: before ? 2 : 4,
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
        final needsGauge = !before && locked.gauge == null && !locked.stepSent;
        return LockedValuesPanel.dashboard(
          dashboardReading: locked.reading,
          evidencePath: locked.evidence.filePath,
          onRescan: cubit.rescan,
          onContinue: needsGauge ? null : cubit.submit,
          sending: submit is SubmitSending,
          error: submit is SubmitFailed ? submit.code : null,
          continueLabel: locked.stepSent ? 'fuel.capture.finish'.tr() : null,
          hideRescan: locked.stepSent,
          slots: [
            PumpWarningList(warnings: locked.warnings),
            if (!before && !locked.stepSent)
              GaugePicker(
                capacityMl: capacityMl,
                selected: locked.gauge,
                onPick: cubit.pickGauge,
              ),
          ],
        );
      },
    );
  }
}
