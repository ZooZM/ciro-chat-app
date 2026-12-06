import 'package:camera/camera.dart' show CameraPreview;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/services/system_settings_service.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/capture_cubit_base.dart';
import '../../bloc/capture_state.dart';
import '../../widgets/camera_header.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/guide_box_overlay.dart';
import '../../widgets/read_tips_sheet.dart';
import '../../widgets/scan_field_chips.dart';
import '../../widgets/step_progress.dart';

typedef LockedBuilder<R> =
    Widget Function(BuildContext context, CaptureLocked<R> locked);

/// The camera screen shared by the dashboard and pump steps: the preview with
/// the guide box, the field chips and torch while scanning, the tips when a
/// read fails, the read-only panel once locked, and the permission and error
/// views. There is no gallery button and no way to type a value (FR-021).
class CaptureScreen<C extends CaptureCubitBase<R>, R> extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.title,
    required this.step,
    required this.box,
    required this.fields,
    required this.hint,
    required this.tipsStep,
    required this.lockedBuilder,
    this.onClose,
    this.onSkip,
    this.onAskOwner,
    this.previewBuilder,
    this.openSettings,
  });

  final String title;

  /// 1-based position in the four-step flow.
  final int step;
  final GuideBox box;
  final List<ScanField> fields;
  final String hint;
  final TipsStep tipsStep;
  final LockedBuilder<R> lockedBuilder;
  final VoidCallback? onClose;
  final VoidCallback? onSkip;
  final VoidCallback? onAskOwner;

  /// Tests replace the real camera preview.
  final Widget Function(BuildContext context, C cubit)? previewBuilder;
  final Future<void> Function()? openSettings;

  @override
  State<CaptureScreen<C, R>> createState() => _CaptureScreenState<C, R>();
}

class _CaptureScreenState<C extends CaptureCubitBase<R>, R>
    extends State<CaptureScreen<C, R>>
    with WidgetsBindingObserver {
  bool _started = false;
  Size _previewSize = Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cubit = context.read<C>();
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      cubit.onAppInactive();
    } else if (state == AppLifecycleState.resumed) {
      cubit.onAppResumed();
    }
  }

  void _startOnce(Size size) {
    if (_started || size.isEmpty) return;
    _started = true;
    _previewSize = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<C>().start(size);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          _startOnce(constraints.biggest);
          return BlocBuilder<C, CaptureState>(
            builder: (context, state) => _body(context, state),
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, CaptureState state) {
    final cubit = context.read<C>();
    final header = SafeArea(
      bottom: false,
      child: CameraHeader(
        title: widget.title,
        stepLabel: 'fuel.capture.step_label'.tr(
          namedArgs: {'n': '${widget.step}'},
        ),
        torchOn: state is CaptureScanning && state.torchOn,
        onTorch: state is CaptureScanning ? cubit.toggleTorch : null,
        onClose: widget.onClose,
      ),
    );

    switch (state) {
      case CaptureInitializing():
        return Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Colors.white),
                  const SizedBox(height: 16),
                  Text(
                    'fuel.capture.starting'.tr(),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            header,
          ],
        );
      case CapturePermissionDenied(:final permanently):
        return Stack(
          children: [
            _MessageView(
              icon: Icons.no_photography_outlined,
              title: 'fuel.capture.permission_title'.tr(),
              body: 'fuel.capture.permission_body'.tr(),
              actionLabel: permanently
                  ? 'fuel.capture.open_settings'.tr()
                  : 'fuel.capture.permission_allow'.tr(),
              onAction: permanently
                  ? () async {
                      await (widget.openSettings ??
                          SystemSettingsService().openAppSettings)();
                    }
                  : cubit.retry,
            ),
            header,
          ],
        );
      case CaptureError(:final code):
        return Stack(
          children: [
            _MessageView(
              icon: Icons.error_outline,
              title: fuelErrorMessage(code),
              actionLabel: 'fuel.common.retry'.tr(),
              onAction: cubit.retry,
            ),
            header,
          ],
        );
      case CaptureLocked():
        return Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.black)),
            header,
            Align(
              alignment: Alignment.bottomCenter,
              child: widget.lockedBuilder(context, state as CaptureLocked<R>),
            ),
          ],
        );
      case CaptureScanning():
      case CaptureReadFailed():
        final scanning = state is CaptureScanning;
        return Stack(
          fit: StackFit.expand,
          children: [
            _preview(context, cubit),
            GuideBoxOverlay(box: widget.box),
            header,
            if (scanning)
              _ScanningHints(
                box: widget.box,
                previewSize: _previewSize,
                hint: widget.hint,
                fields: widget.fields,
                states: state.fields,
                step: widget.step,
              ),
            if (state is CaptureReadFailed)
              Align(
                alignment: Alignment.bottomCenter,
                child: ReadTipsSheet(
                  attempts: state.attempts,
                  step: widget.tipsStep,
                  canAskOwner: state.canAskOwner,
                  onRescan: cubit.rescan,
                  onAskOwner: widget.onAskOwner,
                  onSkip: widget.onSkip,
                ),
              ),
          ],
        );
    }
  }

  Widget _preview(BuildContext context, C cubit) {
    final custom = widget.previewBuilder;
    if (custom != null) return custom(context, cubit);
    final controller = cubit.camera.controller;
    final size = controller.value.previewSize;
    if (size == null) return const SizedBox.shrink();
    // The sensor reports landscape sizes; the screen is portrait.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}

class _ScanningHints extends StatelessWidget {
  const _ScanningHints({
    required this.box,
    required this.previewSize,
    required this.hint,
    required this.fields,
    required this.states,
    required this.step,
  });

  final GuideBox box;
  final Size previewSize;
  final String hint;
  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;
  final int step;

  @override
  Widget build(BuildContext context) {
    final rect = box.toRect(previewSize);
    return Stack(
      children: [
        Positioned(
          left: 24,
          right: 24,
          top: rect.top - 56,
          child: Text(
            hint,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: rect.bottom + 20,
          child: ScanFieldChips(fields: fields, states: states),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 24,
          child: SafeArea(
            top: false,
            child: StepProgress(current: step, onDark: true),
          ),
        ),
      ],
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.body,
  });

  final IconData icon;
  final String title;
  final String? body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 56),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.4),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('message-action'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
