import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../../family_allowance/presentation/widgets/parent_balance_card.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/transaction_item.dart';
import '../bloc/fuel_home_cubit.dart';
import '../widgets/car_tile.dart';
import '../widgets/fuel_error_text.dart';
import '../widgets/fuel_page_text.dart';
import '../widgets/session_summary_card.dart';
import '../widgets/transaction_tile.dart';
import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/rules/liters_display.dart';

/// Opens [location] on top of the home and reloads when it comes back: the
/// session page ends with `go(fuelHome)`, which pops to this page without
/// rebuilding it.
Future<void> _open(BuildContext context, String location) async {
  final cubit = context.read<FuelHomeCubit>();
  await context.push<void>(location);
  if (!cubit.isClosed) unawaited(cubit.load());
}

/// Fuel home: the wallet with **Top up** (FR-060), **Start fueling**, the
/// banner that resumes an open session (FR-056) and the owner's cars.
/// History and requests are added by later phases.
class FuelHomePage extends StatefulWidget {
  const FuelHomePage({super.key});

  @override
  State<FuelHomePage> createState() => _FuelHomePageState();
}

class _FuelHomePageState extends State<FuelHomePage> {
  // The balance stays hidden until tapped, like the wallet home.
  bool _balanceVisible = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('fuel.common.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<FuelHomeCubit, FuelHomeState>(
          builder: (context, state) {
            final active = state.active;
            return RefreshIndicator(
              onRefresh: () async {
                await context.read<FuelHomeCubit>().refreshCars();
                if (context.mounted) {
                  await context.read<ParentWalletCubit>().refresh();
                }
              },
              child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                BlocBuilder<ParentWalletCubit, ParentWalletState>(
                  builder: (context, wallet) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ParentBalanceCard(
                        state: wallet,
                        visible: _balanceVisible,
                        onToggleVisibility: () =>
                            setState(() => _balanceVisible = !_balanceVisible),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          key: const ValueKey('top-up'),
                          onPressed: () =>
                              _open(context, AppRouterName.fuelTopUp),
                          icon: const Icon(Icons.add_card),
                          label: Text('fuel.home.top_up'.tr()),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (state.unpaid.isNotEmpty) ...[
                  _UnpaidBanner(
                    items: state.unpaid,
                    onTopUp: () => _open(context, AppRouterName.fuelTopUp),
                    onView: () => _open(
                      context,
                      AppRouterName.fuelTransactionPath(
                        state.unpaid.first.transaction.id,
                      ),
                    ),
                    onDismiss: context.read<FuelHomeCubit>().dismissUnpaid,
                  ),
                  const SizedBox(height: 16),
                ],
                if (active != null) ...[
                  _ResumeBanner(
                    active,
                    onResume: () => _open(
                      context,
                      AppRouterName.fuelSessionPath(active.session.id),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _StartCard(
                  onStart: () =>
                      _open(context, AppRouterName.fuelStart),
                ),
                if (state.pendingInvitations > 0) ...[
                  const SizedBox(height: 16),
                  _InvitationsEntry(
                    count: state.pendingInvitations,
                    onTap: () => _open(context, AppRouterName.fuelInvitations),
                  ),
                ],
                const SizedBox(height: 24),
                _CarsSection(state: state),
                if (state.drivingCars.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _DrivingSection(cars: state.drivingCars),
                ],
                if (state.cars.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _SpendingSection(state: state),
                ],
                const SizedBox(height: 24),
                const _InfoLinks(),
              ],
            ),
            );
          },
        ),
      ),
    );
  }
}

class _CarsSection extends StatelessWidget {
  const _CarsSection({required this.state});

  final FuelHomeState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FuelHomeCubit>();
    final failed = state.carsError != null && !state.offline;
    return Column(
      key: const ValueKey('cars-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A Wrap, not a Row: at a large text size the button drops below.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'fuel.home.my_cars'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              key: const ValueKey('add-car'),
              onPressed: () => _open(context, AppRouterName.fuelCarNew),
              icon: const Icon(Icons.add),
              label: Text('fuel.home.add_car'.tr()),
            ),
          ],
        ),
        if (state.offline && state.carsSyncedAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LastUpdatedLabel(
              key: const ValueKey('cars-last-updated'),
              syncedAt: state.carsSyncedAt,
            ),
          ),
        if (!state.carsLoaded)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.cars.isEmpty && failed)
          Column(
            key: const ValueKey('cars-error'),
            children: [
              Text('fuel.home.cars_error'.tr()),
              const SizedBox(height: 4),
              FuelErrorText(state.carsError!, textAlign: TextAlign.center),
              TextButton(
                key: const ValueKey('cars-retry'),
                onPressed: cubit.refreshCars,
                child: Text('fuel.common.retry'.tr()),
              ),
            ],
          )
        else if (state.cars.isEmpty)
          _EmptyCars(
            onAdd: () => _open(context, AppRouterName.fuelCarNew),
          )
        else ...[
          if (state.driversCount > 0 || state.sentPending > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                key: const ValueKey('drivers-row'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.groups_outlined, color: AppColors.primaryDark),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'fuel.home.drivers_row'.tr(
                          namedArgs: {
                            'drivers': '${state.driversCount}',
                            'pending': '${state.sentPending}',
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final car in state.cars) ...[
            CarTile(
              car: car,
              onTap: () => _open(
                context,
                AppRouterName.fuelCarPath(car.id),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                key: const ValueKey('cars-error'),
                children: [
                  FuelErrorText(state.carsError!, textAlign: TextAlign.center),
                  TextButton(
                    key: const ValueKey('cars-retry'),
                    onPressed: cubit.refreshCars,
                    child: Text('fuel.common.retry'.tr()),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// This month's spending and the newest fuelings (FR-083).
class _SpendingSection extends StatelessWidget {
  const _SpendingSection({required this.state});

  final FuelHomeState state;

  @override
  Widget build(BuildContext context) {
    final m = state.monthly;
    return Column(
      key: const ValueKey('spending-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'fuel.history.this_month'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 8,
            children: [
              _Figure(
                label: 'fuel.history.spent'.tr(),
                child: MoneyText(
                  Money(m.spentHalalas),
                  key: const ValueKey('month-spent'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              _Figure(
                label: 'fuel.history.fueled'.tr(),
                child: Text(
                  '${LitersDisplay.format(m.litersMl)} ${'fuel.common.liters'.tr()}',
                  key: const ValueKey('month-liters'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (state.recent.isEmpty)
          Text(
            'fuel.history.empty_title'.tr(),
            key: const ValueKey('recent-empty'),
            style: const TextStyle(color: AppColors.textSecondary),
          )
        else
          for (final i in state.recent) ...[
            TransactionTile(
              item: i,
              onTap: () => _open(
                context,
                AppRouterName.fuelTransactionPath(i.transaction.id),
              ),
            ),
            const SizedBox(height: 10),
          ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('see-history'),
            onPressed: () => _open(context, AppRouterName.fuelTransactionsPath()),
            child: Text('fuel.history.see_all'.tr()),
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(color: AppColors.textSecondary)),
      const SizedBox(height: 2),
      child,
    ],
  );
}

/// Anyone can look up prices and partner stations (FR-084, FR-085).
class _InfoLinks extends StatelessWidget {
  const _InfoLinks();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          key: const ValueKey('open-prices'),
          onPressed: () => _open(context, AppRouterName.fuelPrices),
          icon: const Icon(Icons.sell_outlined),
          label: Text('fuel.prices.title'.tr()),
        ),
        OutlinedButton.icon(
          key: const ValueKey('open-stations'),
          onPressed: () => _open(context, AppRouterName.fuelStations),
          icon: const Icon(Icons.local_gas_station_outlined),
          label: Text('fuel.stations.title'.tr()),
        ),
      ],
    );
  }
}

class _InvitationsEntry extends StatelessWidget {
  const _InvitationsEntry({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const ValueKey('invitations-entry'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary),
          ),
          child: Row(
            children: [
              const Icon(Icons.mail_outline, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'fuel.home.invitations_waiting'.tr(
                    namedArgs: {'n': '$count'},
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cars I drive for someone else (FR-075).
class _DrivingSection extends StatelessWidget {
  const _DrivingSection({required this.cars});

  final List<Car> cars;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('driving-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'fuel.home.driving_title'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        for (final car in cars) ...[
          CarTile(
            car: car,
            onTap: () => _open(context, AppRouterName.fuelCarPath(car.id)),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _EmptyCars extends StatelessWidget {
  const _EmptyCars({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('cars-empty'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Icons.directions_car_outlined, size: 40, color: AppColors.primary),
          const SizedBox(height: 8),
          Text(
            'fuel.home.empty_title'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'fuel.home.empty_body'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('empty-add-car'),
            onPressed: onAdd,
            child: Text('fuel.home.add_car'.tr()),
          ),
        ],
      ),
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.local_gas_station,
            size: 44,
            color: AppColors.primaryDark,
          ),
          const SizedBox(height: 10),
          Text(
            'fuel.home.start_subtitle'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('start-fueling'),
            onPressed: onStart,
            child: Text('fuel.home.start_fueling'.tr()),
          ),
        ],
      ),
    );
  }
}

/// FR-055: the failed fueling at the top of home, with **Top up**.
class _UnpaidBanner extends StatelessWidget {
  const _UnpaidBanner({
    required this.items,
    required this.onTopUp,
    required this.onView,
    required this.onDismiss,
  });

  final List<TransactionItem> items;
  final VoidCallback onTopUp;
  final VoidCallback onView;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final body = items.length == 1
        ? 'fuel.home.unpaid_body_one'.tr(
            namedArgs: {'car': transactionCarLabel(items.first)},
          )
        : 'fuel.home.unpaid_body_many'.tr(namedArgs: {'n': '${items.length}'});
    return Container(
      key: const ValueKey('unpaid-banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'fuel.home.unpaid_title'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('unpaid-dismiss'),
                tooltip: 'fuel.home.unpaid_dismiss'.tr(),
                onPressed: onDismiss,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            body,
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('unpaid-top-up'),
                onPressed: onTopUp,
                child: Text('fuel.home.unpaid_top_up'.tr()),
              ),
              TextButton(
                key: const ValueKey('unpaid-view'),
                onPressed: onView,
                child: Text('fuel.home.unpaid_view'.tr()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResumeBanner extends StatelessWidget {
  const _ResumeBanner(this.active, {required this.onResume});

  final StartedSession active;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final step = switch (active.session.status) {
      SessionStatus.tagScanned => 2,
      SessionStatus.dashboardBeforeDone => 3,
      SessionStatus.pumpDone || SessionStatus.dashboardAfterDone => 4,
      _ => 1,
    };
    return Container(
      key: const ValueKey('resume-banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'fuel.home.resume_title'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '${'fuel.home.resume_body'.tr()} '
            '(${'fuel.home.resume_step'.tr(namedArgs: {'n': '$step'})})',
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          if (active.car != null || active.station != null) ...[
            const SizedBox(height: 12),
            SessionSummaryCard(car: active.car, station: active.station),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('resume'),
            onPressed: () =>
                context.push(AppRouterName.fuelSessionPath(active.session.id)),
            child: Text('fuel.home.resume_button'.tr()),
          ),
        ],
      ),
    );
  }
}
