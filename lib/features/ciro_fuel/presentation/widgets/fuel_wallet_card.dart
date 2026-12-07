import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/allowance_error_text.dart';
import '../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import 'fuel_logo.dart';
import 'fuel_style.dart';

/// The green-to-teal card of the real UI, with the faint pump nozzle drawn in
/// its corner. The owner home's wallet card and the receipt's card use it.
class FuelGradientCard extends StatelessWidget {
  const FuelGradientCard({
    super.key,
    required this.child,
    this.gradient = FuelColors.wallet,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final Gradient gradient;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: FuelColors.heroShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(
            top: -18,
            end: 36,
            child: Transform.rotate(
              angle: -0.5,
              child: Icon(
                Icons.local_gas_station_rounded,
                size: 120,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// The owner's Ciro wallet on Fuel home (FR-060): the balance, hidden until
/// tapped, **Top up**, and this month's spending and liters (FR-083), which
/// stay visible (design/screens.md §8, R-10).
class FuelWalletCard extends StatelessWidget {
  const FuelWalletCard({
    super.key,
    required this.state,
    required this.visible,
    required this.onToggleVisibility,
    required this.onTopUp,
    this.spent,
    this.liters,
  });

  final ParentWalletState state;
  final bool visible;
  final VoidCallback onToggleVisibility;
  final VoidCallback onTopUp;

  /// This month's figures; left out for a user with no car of their own.
  final Widget? spent;
  final Widget? liters;

  @override
  Widget build(BuildContext context) {
    final wallet = state.wallet;
    final locale = context.locale.toString();
    final String amount;
    if (wallet == null) {
      amount = '—';
    } else if (!visible) {
      amount = '****';
    } else {
      amount = formatMoney(
        wallet.balance,
        locale,
        currency: 'allowance.currency'.tr(),
      );
    }
    final offline = state.errorCode == 'OFFLINE' && wallet?.syncedAt != null;
    const label = TextStyle(color: Colors.white70, fontSize: 14);
    return FuelGradientCard(
      key: const ValueKey('wallet-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FuelLogo(height: 30, onDark: true),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 14,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(FuelRadius.button),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'fuel.home.wallet_title'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (wallet == null && !state.loaded)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    amount,
                                    key: const ValueKey('wallet-balance'),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('balance-toggle'),
                                tooltip: visible
                                    ? 'fuel.home.hide_balance'.tr()
                                    : 'fuel.home.show_balance'.tr(),
                                onPressed: onToggleVisibility,
                                icon: Icon(
                                  visible
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              FilledButton.icon(
                key: const ValueKey('top-up'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: FuelColors.primary,
                  minimumSize: const Size(0, 50),
                ),
                onPressed: onTopUp,
                icon: const Icon(Icons.add),
                label: Text('fuel.home.top_up'.tr()),
              ),
            ],
          ),
          if (offline) ...[
            const SizedBox(height: 6),
            LastUpdatedLabel(
              syncedAt: wallet!.syncedAt,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ] else if (wallet == null && state.errorCode != null) ...[
            const SizedBox(height: 6),
            Text(
              allowanceErrorMessage(state.errorCode),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
          if (spent != null && liters != null) ...[
            const SizedBox(height: 18),
            Divider(color: Colors.white.withValues(alpha: 0.25)),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Stat(
                      label: 'fuel.home.month_spent'.tr(),
                      style: label,
                      child: spent!,
                    ),
                  ),
                  VerticalDivider(
                    width: 24,
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                  Expanded(
                    child: _Stat(
                      label: 'fuel.home.month_liters'.tr(),
                      style: label,
                      child: liters!,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.style, required this.child});

  final String label;
  final TextStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: style),
      const SizedBox(height: 6),
      DefaultTextStyle.merge(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
        child: child,
      ),
    ],
  );
}
