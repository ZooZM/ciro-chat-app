import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_session.dart';
import '../../../domain/rules/liters_display.dart';
import '../../bloc/fuel_result_cubit.dart';
import '../../widgets/payment_status_chip.dart';
import '../../widgets/rejection_reason_text.dart';
import '../../widgets/session_summary_card.dart';
import '../../widgets/fuel_labels.dart';

/// The end of a session (FR-050 to FR-055): accepted with the live payment
/// status, or rejected / payment failed with what to do next. It follows
/// [FuelResultCubit], which follows the cache.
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
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.offline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'fuel.result.offline_note'.tr(),
                    key: const ValueKey('result-offline'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              _Title(state),
              const SizedBox(height: 16),
              SessionSummaryCard(
                car: state.started?.car,
                station: state.started?.station,
              ),
              const SizedBox(height: 16),
              if (state.isRejected)
                _Rejected(session: session)
              else
                _Accepted(state: state, session: session),
              if (failed) ...[
                const SizedBox(height: 16),
                _NextSteps(
                  walletEmpty: state.walletEmpty,
                  onStartAgain: onStartAgain,
                ),
              ],
              const SizedBox(height: 12),
              TextButton(
                key: const ValueKey('result-home'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                ),
                onPressed: onHome,
                child: Text('fuel.result.back_home'.tr()),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.state);

  final FuelResultState state;

  @override
  Widget build(BuildContext context) {
    final (icon, color, text) = state.isRejected
        ? (
            Icons.cancel_outlined,
            AppColors.error,
            'fuel.result.rejected_title'.tr(),
          )
        : state.paymentFailed
        ? (
            Icons.error_outline,
            AppColors.error,
            'fuel.result.failed_title'.tr(),
          )
        : (
            Icons.check_circle_outline,
            AppColors.success,
            'fuel.result.accepted_title'.tr(),
          );
    return Column(
      children: [
        Icon(icon, size: 56, color: color),
        const SizedBox(height: 8),
        Text(
          text,
          key: const ValueKey('result-title'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'fuel.result.reasons_title'.tr(),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          RejectionReasonList(session: session),
        ],
      ),
    );
  }
}

class _Accepted extends StatelessWidget {
  const _Accepted({required this.state, required this.session});

  final FuelResultState state;
  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    final payment = state.payment;
    final when = (session.completedAt ?? session.updatedAt).toLocal();
    final total = payment?.amountHalalas ?? session.totalHalalas;
    final price = session.unitPriceMilli;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          if (session.fuelType != null)
            _Row(
              'fuel.result.fuel'.tr(),
              Text(fuelTypeLabel(session.fuelType!)),
            ),
          if (session.litersMl != null)
            _Row(
              'fuel.result.liters'.tr(),
              Text(
                '${LitersDisplay.format(session.litersMl!)} ${'fuel.common.liters'.tr()}',
                key: const ValueKey('result-liters'),
              ),
            ),
          if (price != null)
            _Row(
              'fuel.result.price_per_liter'.tr(),
              price % 10 == 0
                  ? MoneyText(Money(price ~/ 10))
                  : Text(
                      '${LitersDisplay.format(price, decimals: 3)} ${'fuel.common.sar'.tr()}',
                    ),
            ),
          if (total != null)
            _Row(
              'fuel.result.total'.tr(),
              MoneyText(
                Money(total),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          _Row(
            'fuel.result.when'.tr(),
            Text(
              DateFormat.yMMMd(context.locale.toString()).add_jm().format(when),
            ),
          ),
          const Divider(height: 24),
          if (!state.paymentFailed)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'fuel.result.accepted_paid_from'.tr(),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: payment == null
                ? Text(
                    'fuel.result.checking'.tr(),
                    key: const ValueKey('payment-unknown'),
                    style: const TextStyle(color: AppColors.textSecondary),
                  )
                : PaymentStatusChip(payment.status),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        Flexible(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontWeight: FontWeight.w600),
            child: value,
          ),
        ),
      ],
    ),
  );
}

class _NextSteps extends StatelessWidget {
  const _NextSteps({required this.walletEmpty, required this.onStartAgain});

  final bool walletEmpty;
  final VoidCallback onStartAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'fuel.result.no_payment'.tr(),
          key: const ValueKey('no-payment'),
          style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4),
        ),
        if (walletEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'fuel.result.wallet_empty'.tr(),
            key: const ValueKey('wallet-empty'),
            style: const TextStyle(color: AppColors.error, height: 1.4),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'fuel.result.pay_another_way'.tr(),
          style: const TextStyle(height: 1.4),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('start-again'),
          onPressed: onStartAgain,
          child: Text('fuel.result.start_again'.tr()),
        ),
        const SizedBox(height: 6),
        Text(
          'fuel.result.start_again_note'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
