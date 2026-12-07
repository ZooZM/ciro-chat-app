import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/fuel_session.dart';
import '../../../domain/rules/liters_display.dart';
import '../../bloc/fuel_result_cubit.dart';
import '../../widgets/check_row.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_logo.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/fuel_wallet_card.dart';
import '../../widgets/icon_box.dart';
import '../../widgets/info_row.dart';
import '../../widgets/payment_status_chip.dart';
import '../../widgets/rejection_reason_text.dart';
import '../../widgets/session_summary_card.dart';

/// The end of a session (FR-050 to FR-055): accepted with the live payment
/// status, rejected / payment failed with what to do next, or a manual check
/// waiting for the car owner (API.md §9.3). It follows [FuelResultCubit],
/// which follows the cache.
///
/// Accepted looks like the real UI's receipt (design/screens.md §8, R-9): the
/// status pill, the wallet card with the Ciro logo and the amount, then the
/// details. No bank or card marks.
class FuelResultView extends StatelessWidget {
  const FuelResultView({
    super.key,
    required this.onStartAgain,
    required this.onHome,
  });

  final VoidCallback onStartAgain;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FuelResultCubit, FuelResultState>(
      builder: (context, state) {
        final session = state.session;
        if (session == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final failed = state.isRejected || state.paymentFailed;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.offline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'fuel.result.offline_note'.tr(),
                    key: const ValueKey('result-offline'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: FuelColors.textSecondary,
                    ),
                  ),
                ),
              if (state.awaitingOwner) ...[
                const _AwaitingOwner(),
                const SizedBox(height: 16),
                SessionSummaryCard(
                  car: state.started?.car,
                  station: state.started?.station,
                ),
                const SizedBox(height: 22),
                OutlinedButton.icon(
                  key: const ValueKey('result-home'),
                  onPressed: onHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text('fuel.result.back_home'.tr()),
                ),
              ] else if (failed) ...[
                _FailedTitle(rejected: state.isRejected),
                const SizedBox(height: 16),
                SessionSummaryCard(
                  car: state.started?.car,
                  station: state.started?.station,
                ),
                const SizedBox(height: 16),
                if (state.isRejected)
                  _Rejected(session: session)
                else
                  _Details(state: state, session: session, showTotal: true),
                const SizedBox(height: 18),
                _NextSteps(onStartAgain: onStartAgain),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('result-home'),
                  onPressed: onHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text('fuel.result.back_home'.tr()),
                ),
              ] else ...[
                _Receipt(state: state, session: session),
                const SizedBox(height: 22),
                FilledButton.icon(
                  key: const ValueKey('result-home'),
                  onPressed: onHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text('fuel.result.back_home'.tr()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Accepted: the pill, the card and the details.
class _Receipt extends StatelessWidget {
  const _Receipt({required this.state, required this.session});

  final FuelResultState state;
  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    final payment = state.payment;
    final total = payment?.amountHalalas ?? session.totalHalalas;
    final completed = payment?.status == PaymentStatus.completed;
    final car = state.started?.car;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: payment == null
              ? Container(
                  key: const ValueKey('payment-unknown'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: FuelColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                  ),
                  child: Text(
                    'fuel.result.checking'.tr(),
                    style: const TextStyle(
                      color: FuelColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : PaymentStatusChip(payment.status),
        ),
        const SizedBox(height: 16),
        FuelGradientCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      car == null
                          ? 'fuel.start.car_unknown'.tr()
                          : '${car.brand} ${car.model}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const FuelLogo(height: 34, onDark: true),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                completed
                    ? 'fuel.result.total'.tr()
                    : 'fuel.result.amount'.tr(),
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              if (total != null)
                MoneyText(
                  Money(total),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          completed
              ? 'fuel.result.paid_to_station'.tr()
              : 'fuel.result.accepted_title'.tr(),
          key: const ValueKey('result-title'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        _Details(state: state, session: session, showTotal: false),
      ],
    );
  }
}

/// Manual verification: the car owner reads the pump photo and decides
/// within 10 minutes. The screen polls until then.
class _AwaitingOwner extends StatelessWidget {
  const _AwaitingOwner();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('awaiting-owner'),
      children: [
        const IconBox(
          Icons.hourglass_top_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.warning,
          background: FuelColors.warningLight,
        ),
        const SizedBox(height: 12),
        Text(
          'fuel.result.awaiting_owner_title'.tr(),
          key: const ValueKey('result-title'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'fuel.result.awaiting_owner_body'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: FuelColors.textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ],
    );
  }
}

class _FailedTitle extends StatelessWidget {
  const _FailedTitle({required this.rejected});

  final bool rejected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconBox(
          rejected ? Icons.close_rounded : Icons.error_outline_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.error,
          background: FuelColors.errorLight,
        ),
        const SizedBox(height: 12),
        Text(
          rejected
              ? 'fuel.result.rejected_title'.tr()
              : 'fuel.result.failed_title'.tr(),
          key: const ValueKey('result-title'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _Rejected extends StatelessWidget {
  const _Rejected({required this.session});

  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: fuelCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'fuel.result.reasons_title'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          RejectionReasonList(session: session),
        ],
      ),
    );
  }
}

/// The fueling details. [showTotal] adds the amount as a row (when there is
/// no wallet card above).
class _Details extends StatelessWidget {
  const _Details({
    required this.state,
    required this.session,
    required this.showTotal,
  });

  final FuelResultState state;
  final FuelSession session;
  final bool showTotal;

  @override
  Widget build(BuildContext context) {
    final payment = state.payment;
    final when = (session.completedAt ?? session.updatedAt).toLocal();
    final total = payment?.amountHalalas ?? session.totalHalalas;
    final price = session.unitPriceMilli;
    final station = state.started?.station;
    return RowsCard(
      children: [
        if (session.fuelType != null)
          InfoRow(
            label: 'fuel.result.fuel'.tr(),
            value: fuelTypeLabel(session.fuelType!),
          ),
        if (session.litersMl != null)
          InfoRow(
            label: 'fuel.result.liters'.tr(),
            value: '',
            valueWidget: Text(
              '${LitersDisplay.format(session.litersMl!)} ${'fuel.common.liters'.tr()}',
              key: const ValueKey('result-liters'),
              textAlign: TextAlign.end,
            ),
          ),
        if (price != null)
          InfoRow(
            label: 'fuel.result.price_per_liter'.tr(),
            value: '',
            valueWidget: price % 10 == 0
                ? MoneyText(Money(price ~/ 10), textAlign: TextAlign.end)
                : Text(
                    '${LitersDisplay.format(price, decimals: 3)} ${'fuel.common.sar'.tr()}',
                    textAlign: TextAlign.end,
                  ),
          ),
        if (station != null && !showTotal)
          InfoRow(label: 'fuel.result.station'.tr(), value: station.name),
        InfoRow(
          label: 'fuel.result.when'.tr(),
          value: DateFormat.yMMMd(
            context.locale.toString(),
          ).add_jm().format(when),
        ),
        if (showTotal && total != null)
          InfoRow(
            label: 'fuel.result.amount'.tr(),
            value: '',
            valueWidget: MoneyText(Money(total), textAlign: TextAlign.end),
          ),
        if (!state.paymentFailed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const IconBox(
                  Icons.account_balance_wallet_outlined,
                  size: 40,
                  radius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'fuel.result.accepted_paid_from'.tr(),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: FuelColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (state.paymentFailed && payment != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PaymentStatusChip(payment.status),
            ),
          ),
      ],
    );
  }
}

class _NextSteps extends StatelessWidget {
  const _NextSteps({required this.onStartAgain});

  final VoidCallback onStartAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: FuelColors.warningLight,
            borderRadius: BorderRadius.circular(FuelRadius.tile),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'fuel.result.no_payment'.tr(),
                key: const ValueKey('no-payment'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'fuel.result.pay_another_way'.tr(),
                style: const TextStyle(height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          key: const ValueKey('start-again'),
          onPressed: onStartAgain,
          icon: const Icon(Icons.refresh_rounded),
          label: Text('fuel.result.start_again'.tr()),
        ),
        const SizedBox(height: 6),
        Text(
          'fuel.result.start_again_note'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: FuelColors.textSecondary),
        ),
      ],
    );
  }
}
