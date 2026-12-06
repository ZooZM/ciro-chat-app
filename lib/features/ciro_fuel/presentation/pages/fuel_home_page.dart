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
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../bloc/fuel_home_cubit.dart';
import '../widgets/car_tile.dart';
import '../widgets/fuel_error_text.dart';
import '../widgets/fuel_page_text.dart';
import '../widgets/session_summary_card.dart';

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
                const SizedBox(height: 24),
                _CarsSection(state: state),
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
