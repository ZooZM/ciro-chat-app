import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_to_ask_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';

/// Step 3a (FR-037): which fuel to ask for, the published price per liter, and
/// a reminder to keep the pump display readable. Continue opens the pump camera.
class FuelToAskView extends StatelessWidget {
  const FuelToAskView({super.key, required this.fuelType, required this.onContinue});

  final FuelType? fuelType;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final fuel = fuelType;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.local_gas_station, size: 56, color: AppColors.primary),
          const SizedBox(height: 12),
          Text(
            'fuel.session.fuel_to_ask_title'.tr(
              namedArgs: {'fuel': fuel == null ? '' : fuelTypeLabel(fuel)},
            ),
            key: const ValueKey('ask-title'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          BlocBuilder<FuelToAskCubit, FuelToAskState>(
            builder: (context, state) => switch (state) {
              FuelToAskLoading() => const Center(child: CircularProgressIndicator()),
              FuelToAskError(:final code) => Column(
                children: [
                  FuelErrorText(code, textAlign: TextAlign.center),
                  TextButton(
                    key: const ValueKey('retry-price'),
                    onPressed: () => context.read<FuelToAskCubit>().load(fuel),
                    child: Text('fuel.common.retry'.tr()),
                  ),
                ],
              ),
              FuelToAskReady(:final priceMilli, :final updatedAt) => _Price(priceMilli, updatedAt),
            },
          ),
          const SizedBox(height: 16),
          Text(
            'fuel.session.fuel_to_ask_body'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const Spacer(),
          FilledButton(
            key: const ValueKey('continue'),
            onPressed: onContinue,
            child: Text('fuel.session.fuel_to_ask_continue'.tr()),
          ),
        ],
      ),
    );
  }
}

class _Price extends StatelessWidget {
  const _Price(this.milli, this.updatedAt);

  final int milli;
  final DateTime updatedAt;

  @override
  Widget build(BuildContext context) {
    final whole = milli % 10 == 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Text('fuel.session.fuel_to_ask_price'.tr(), style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          if (whole)
            MoneyText(
              Money(milli ~/ 10),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
            )
          else
            Text(
              '${(milli / 1000).toStringAsFixed(3)} ${'fuel.common.sar'.tr()}',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
            ),
          const SizedBox(height: 4),
          Text(
            'fuel.session.fuel_to_ask_updated'.tr(
              namedArgs: {'when': DateFormat.yMMMd(context.locale.toString()).add_jm().format(updatedAt.toLocal())},
            ),
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
