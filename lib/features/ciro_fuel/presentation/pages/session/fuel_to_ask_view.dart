import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_to_ask_cubit.dart';
import '../../widgets/check_row.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/info_row.dart';

/// Step 2, fueling (FR-037, design/screens.md §8, R-4): which fuel to ask
/// for, its published price and when it was updated, and a reminder to keep
/// the pump display readable. Continue opens the pump camera.
class FuelToAskView extends StatelessWidget {
  const FuelToAskView({
    super.key,
    required this.fuelType,
    required this.onContinue,
  });

  final FuelType? fuelType;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final fuel = fuelType;
    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _PumpRings()),
                const SizedBox(height: 20),
                Text(
                  'fuel.session.fuel_to_ask_title'.tr(
                    namedArgs: {'fuel': fuel == null ? '' : fuelTypeLabel(fuel)},
                  ),
                  key: const ValueKey('ask-title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'fuel.session.fuel_to_ask_body'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: FuelColors.textSecondary,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                BlocBuilder<FuelToAskCubit, FuelToAskState>(
                  builder: (context, state) => switch (state) {
                    FuelToAskLoading() => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    FuelToAskError(:final code) => Container(
                      padding: const EdgeInsets.all(16),
                      decoration: fuelCardDecoration(),
                      child: Column(
                        children: [
                          FuelErrorText(code, textAlign: TextAlign.center),
                          TextButton(
                            key: const ValueKey('retry-price'),
                            onPressed: () =>
                                context.read<FuelToAskCubit>().load(fuel),
                            child: Text('fuel.common.retry'.tr()),
                          ),
                        ],
                      ),
                    ),
                    FuelToAskReady(:final priceMilli, :final updatedAt) =>
                      _PriceCard(
                        fuel: fuel,
                        milli: priceMilli,
                        updatedAt: updatedAt,
                      ),
                  },
                ),
                const SizedBox(height: 14),
                const _PayTip(),
                const Spacer(),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('continue'),
                  onPressed: onContinue,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text('fuel.session.fuel_to_ask_continue'.tr()),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The pump icon in soft rings, as on the real UI's fueling screen.
class _PumpRings extends StatelessWidget {
  const _PumpRings();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      height: 176,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [FuelColors.primaryLight, Color(0x00E2F3EC)],
          stops: [0.55, 1],
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 112,
        height: 112,
        decoration: const BoxDecoration(
          color: FuelColors.surface,
          shape: BoxShape.circle,
          boxShadow: FuelColors.cardShadow,
        ),
        child: const Icon(
          Icons.local_gas_station_outlined,
          size: 52,
          color: FuelColors.primary,
        ),
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.fuel,
    required this.milli,
    required this.updatedAt,
  });

  final FuelType? fuel;
  final int milli;
  final DateTime updatedAt;

  @override
  Widget build(BuildContext context) {
    final whole = milli % 10 == 0;
    final f = fuel;
    final when = DateFormat.yMMMd(
      context.locale.toString(),
    ).add_jm().format(updatedAt.toLocal());
    return RowsCard(
      children: [
        if (f != null)
          InfoRow(label: 'fuel.result.fuel'.tr(), value: fuelTypeLabel(f)),
        InfoRow(
          label: 'fuel.session.fuel_to_ask_price'.tr(),
          value: '',
          highlight: true,
          valueWidget: whole
              ? MoneyText(Money(milli ~/ 10), textAlign: TextAlign.end)
              : Text(
                  '${(milli / 1000).toStringAsFixed(3)} ${'fuel.common.sar'.tr()}',
                  textAlign: TextAlign.end,
                ),
        ),
        InfoRow(
          label: 'fuel.session.price_updated'.tr(),
          value: when,
        ),
      ],
    );
  }
}

/// Where the money comes from, said once before the pump photo.
class _PayTip extends StatelessWidget {
  const _PayTip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: FuelColors.primaryLight,
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: FuelColors.primaryDark,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'fuel.session.pay_tip'.tr(),
              style: const TextStyle(
                color: FuelColors.primaryDark,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
