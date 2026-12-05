import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../bloc/parent_wallet_cubit.dart';
import 'allowance_error_text.dart';
import 'last_updated_label.dart';
import 'money_text.dart';

/// The wallet home's balance card with the user's real Ciro wallet balance
/// (FR-026). It keeps the look of the original card; offline it shows the
/// cached balance with its "Updated …" time (FR-074).
class ParentBalanceCard extends StatelessWidget {
  final ParentWalletState state;
  final bool visible;
  final VoidCallback onToggleVisibility;

  const ParentBalanceCard({
    super.key,
    required this.state,
    required this.visible,
    required this.onToggleVisibility,
  });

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
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.walletGradientEnd],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Flexible, so a large text size wraps the label instead of overflowing.
              Expanded(
                child: Text(
                  'wallet.currentBalance'.tr(),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                onPressed: onToggleVisibility,
                icon: Icon(
                  visible ? Icons.visibility : Icons.visibility_off,
                  color: Colors.white,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (wallet == null && !state.loaded)
            const SizedBox(
              height: 34,
              width: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            )
          else
            // Scaled down, never cut off: a balance must always read in full.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                amount,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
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
        ],
      ),
    );
  }
}
