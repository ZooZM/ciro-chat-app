import 'dart:io' show Platform;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/services/system_settings_service.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_start_cubit.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/low_balance_hint.dart';
import '../../widgets/session_summary_card.dart';
import '../../widgets/step_progress.dart';

/// Step 1: tap the car tag, or scan the car QR code (FR-010 to FR-016).
class FuelStartPage extends StatefulWidget {
  const FuelStartPage({super.key, this.isAndroid, this.openSettings});

  /// Test seams.
  final bool? isAndroid;
  final SystemSettingsService? openSettings;

  @override
  State<FuelStartPage> createState() => _FuelStartPageState();
}

class _FuelStartPageState extends State<FuelStartPage>
    with WidgetsBindingObserver {
  late final SystemSettingsService _settings =
      widget.openSettings ?? SystemSettingsService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FuelStartCubit>().init();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cubit = context.read<FuelStartCubit>();
    if (state == AppLifecycleState.paused) cubit.onAppPaused();
    if (state == AppLifecycleState.resumed) cubit.recheck();
  }

  bool get _android => widget.isAndroid ?? Platform.isAndroid;

  Future<void> _scanQr() async {
    final cubit = context.read<FuelStartCubit>();
    final raw = await context.push<String>(AppRouterName.fuelStartQr);
    if (raw != null && mounted) await cubit.startWithQr(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: FuelPageText(
        child: SafeArea(
          child: _WalletBalanceBridge(
            child: Column(
              children: [
                FlowHeader(
                  title: 'fuel.start.title'.tr(),
                  stepLabel: 'fuel.capture.step_label'.tr(
                    namedArgs: {'n': '1'},
                  ),
                  onClose: () => context.pop(),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: const StepProgress(current: 1),
                ),
                Expanded(
                  child: BlocBuilder<FuelStartCubit, FuelStartState>(
                    builder: (context, state) => SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: _content(context, state),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, FuelStartState state) {
    final cubit = context.read<FuelStartCubit>();
    switch (state) {
      case StartChecking():
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(48),
            child: CircularProgressIndicator(),
          ),
        );
      case StartReady(:final availability):
        return _ready(context, cubit, availability);
      case StartReadingTag():
        return _busy(
          'fuel.start.tap_waiting'.tr(),
          icon: Icons.nfc,
          action: TextButton(
            onPressed: cubit.onAppPaused,
            child: Text('fuel.start.tap_cancel'.tr()),
          ),
        );
      case StartLocating():
        return _busy('fuel.start.locating'.tr());
      case StartStarting():
        return _busy('fuel.start.starting'.tr());
      case StartLocationProblem(:final problem):
        return _locationProblem(context, cubit, problem);
      case StartError(:final code):
        return _problem(
          FuelErrorText(code, textAlign: TextAlign.center),
          cubit,
        );
      case StartQrNotCiro():
        return _problem(
          Text(
            'fuel.start.qr_not_ciro'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.error, height: 1.4),
          ),
          cubit,
        );
      case StartStarted(:final started, :final hint):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'fuel.start.started_title'.tr(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SessionSummaryCard(car: started.car, station: started.station),
            if (hint != null) ...[
              const SizedBox(height: 12),
              LowBalanceHintBanner(
                balanceHalalas: hint.balanceHalalas,
                onTopUp: () => context.push(AppRouterName.fuelTopUp),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('continue'),
              onPressed: () =>
                  context.go(AppRouterName.fuelSessionPath(started.session.id)),
              child: Text('fuel.common.continue'.tr()),
            ),
          ],
        );
    }
  }

  Widget _ready(BuildContext context, FuelStartCubit cubit, TagAvailability a) {
    final steps = [
      'fuel.start.s1'.tr(),
      'fuel.start.s2'.tr(),
      'fuel.start.s3'.tr(),
      'fuel.start.s4'.tr(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: AppColors.primaryLight,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(steps[i], key: ValueKey('step-${i + 1}'))),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'fuel.start.partner_reminder'.tr(),
          key: const ValueKey('reminder'),
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 24),
        if (a == TagAvailability.enabled) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Icon(Icons.nfc, size: 44, color: AppColors.primary),
                const SizedBox(height: 8),
                Text(
                  'fuel.start.tap_prompt'.tr(),
                  key: const ValueKey('tap-prompt'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text('fuel.start.tap_hint'.tr(), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton(
                  key: const ValueKey('tap'),
                  onPressed: cubit.startWithTag,
                  child: Text('fuel.start.tap_prompt'.tr()),
                ),
              ],
            ),
          ),
        ] else
          Text(
            a == TagAvailability.disabled
                ? 'fuel.start.nfc_off'.tr()
                : 'fuel.start.nfc_unsupported'.tr(),
            key: const ValueKey('nfc-note'),
            style: const TextStyle(height: 1.4),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('scan-qr'),
          onPressed: _scanQr,
          icon: const Icon(Icons.qr_code_scanner),
          label: Text('fuel.start.scan_qr'.tr()),
        ),
        if (a == TagAvailability.disabled && _android)
          TextButton(
            key: const ValueKey('nfc-settings'),
            onPressed: _settings.openNfcSettings,
            child: Text('fuel.start.open_nfc_settings'.tr()),
          ),
      ],
    );
  }

  Widget _busy(String text, {IconData? icon, Widget? action}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        if (icon == null)
          const CircularProgressIndicator()
        else
          Icon(icon, size: 56, color: AppColors.primary),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        if (action != null) action,
      ],
    ),
  );

  Widget _locationProblem(
    BuildContext context,
    FuelStartCubit cubit,
    LocationProblem p,
  ) {
    final text = switch (p) {
      LocationProblem.denied => 'fuel.start.location_denied'.tr(),
      LocationProblem.deniedForever =>
        'fuel.start.location_denied_forever'.tr(),
      LocationProblem.serviceOff => 'fuel.start.location_service_off'.tr(),
      LocationProblem.timeout => 'fuel.start.location_timeout'.tr(),
    };
    final settingsAction = switch (p) {
      LocationProblem.deniedForever => (
        'fuel.start.open_settings'.tr(),
        _settings.openAppSettings,
      ),
      LocationProblem.serviceOff => (
        'fuel.start.open_settings'.tr(),
        _settings.openLocationSettings,
      ),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          const Icon(
            Icons.location_off_outlined,
            size: 52,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            'fuel.start.location_denied_title'.tr(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            key: const ValueKey('location-text'),
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 20),
          if (settingsAction != null)
            FilledButton(
              key: const ValueKey('location-settings'),
              onPressed: () => settingsAction.$2(),
              child: Text(settingsAction.$1),
            ),
          TextButton(
            key: const ValueKey('try-again'),
            onPressed: cubit.reset,
            child: Text('fuel.common.retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _problem(Widget message, FuelStartCubit cubit) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        const Icon(Icons.error_outline, size: 52, color: AppColors.error),
        const SizedBox(height: 12),
        message,
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('try-again'),
          onPressed: cubit.reset,
          child: Text('fuel.common.retry'.tr()),
        ),
      ],
    ),
  );
}

/// Forwards the wallet balance to the cubit when family_allowance's cubit is
/// in scope (the router provides it); nothing else.
class _WalletBalanceBridge extends StatelessWidget {
  const _WalletBalanceBridge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    ParentWalletCubit? wallet;
    try {
      wallet = context.read<ParentWalletCubit>();
    } catch (_) {
      return child;
    }
    final cubit = context.read<FuelStartCubit>();
    cubit.setOwnerBalance(wallet.state.wallet?.balance.halalas);
    return BlocListener<ParentWalletCubit, ParentWalletState>(
      listener: (_, s) => cubit.setOwnerBalance(s.wallet?.balance.halalas),
      child: child,
    );
  }
}
