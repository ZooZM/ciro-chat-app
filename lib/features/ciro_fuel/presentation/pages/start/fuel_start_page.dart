import 'dart:io' show Platform;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/services/system_settings_service.dart';
import '../../widgets/fuel_style.dart';
import '../../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_start_cubit.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/check_row.dart';
import '../../widgets/icon_box.dart';
import '../../widgets/low_balance_hint.dart';
import '../../widgets/section_header.dart';
import '../../widgets/vehicle_hero_card.dart';

/// Before step 1: the four steps, then tap the car tag or scan the car QR
/// code (FR-010 to FR-016). Once the session opens, the car's hero card and
/// the station (design/screens.md §8, R-1, R-2).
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
      backgroundColor: FuelColors.background,
      body: FuelPageText(
        child: SafeArea(
          child: _WalletBalanceBridge(
            child: Column(
              children: [
                FlowHeader(
                  title: 'fuel.start.title'.tr(),
                  stepLabel: 'fuel.start.subtitle'.tr(),
                  onBack: () => context.pop(),
                ),
                Expanded(
                  child: BlocBuilder<FuelStartCubit, FuelStartState>(
                    builder: (context, state) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
            style: const TextStyle(color: FuelColors.error, height: 1.4),
          ),
          cubit,
        );
      case StartStarted(:final started, :final hint):
        final station = started.station;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VehicleHeroCard(car: started.car),
            const SizedBox(height: 22),
            Text(
              'fuel.start.started_title'.tr(),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            if (station != null) ...[
              const SizedBox(height: 12),
              StationCard(station: station),
            ],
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
              child: Text('fuel.start.begin'.tr()),
            ),
          ],
        );
    }
  }

  Widget _ready(BuildContext context, FuelStartCubit cubit, TagAvailability a) {
    // design/screens.md §8, R-2: four numbered steps; the tag tap that opens
    // the session is not one of them.
    final steps = [
      (Icons.speed_rounded, 'fuel.start.s1'.tr(), 'fuel.start.s1_sub'.tr()),
      (
        Icons.local_gas_station_outlined,
        'fuel.start.s2'.tr(),
        'fuel.start.s2_sub'.tr(),
      ),
      (Icons.crop_free_rounded, 'fuel.start.s3'.tr(), 'fuel.start.s3_sub'.tr()),
      (
        Icons.account_balance_wallet_outlined,
        'fuel.start.s4'.tr(),
        'fuel.start.s4_sub'.tr(),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'fuel.start.steps_title'.tr()),
        const SizedBox(height: 12),
        RowsCard(
          children: [
            for (var i = 0; i < steps.length; i++)
              Padding(
                key: ValueKey('step-${i + 1}'),
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    IconBox(steps[i].$1, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}. ${steps[i].$2}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            steps[i].$3,
                            style: const TextStyle(
                              fontSize: 14,
                              color: FuelColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.location_on_outlined,
              color: FuelColors.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'fuel.start.partner_reminder'.tr(),
                key: const ValueKey('reminder'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: FuelColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (a == TagAvailability.enabled) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: fuelCardDecoration(),
            child: Column(
              children: [
                const IconBox(Icons.nfc_rounded, size: 64, radius: 20),
                const SizedBox(height: 12),
                Text(
                  'fuel.start.tap_prompt'.tr(),
                  key: const ValueKey('tap-prompt'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'fuel.start.tap_hint'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: FuelColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const ValueKey('tap'),
            onPressed: cubit.startWithTag,
            icon: const Icon(Icons.nfc_rounded),
            label: Text('fuel.start.tap_prompt'.tr()),
          ),
        ] else
          Container(
            key: const ValueKey('nfc-note'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: FuelColors.warningLight,
              borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            ),
            child: Text(
              a == TagAvailability.disabled
                  ? 'fuel.start.nfc_off'.tr()
                  : 'fuel.start.nfc_unsupported'.tr(),
              style: const TextStyle(height: 1.5),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('scan-qr'),
          onPressed: _scanQr,
          icon: const Icon(Icons.qr_code_scanner_rounded),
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
          IconBox(icon, size: 88, radius: 44),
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
          const IconBox(
            Icons.location_off_outlined,
            size: 76,
            radius: 38,
            color: FuelColors.warning,
            background: FuelColors.warningLight,
          ),
          const SizedBox(height: 12),
          Text(
            'fuel.start.location_denied_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
        const IconBox(
          Icons.error_outline_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.error,
          background: FuelColors.errorLight,
        ),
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
