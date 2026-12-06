import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../bloc/fuel_home_cubit.dart';
import '../widgets/fuel_page_text.dart';
import '../widgets/session_summary_card.dart';

/// Fuel home. This part: **Start fueling** and the banner that resumes an open
/// session (FR-056). Cars, history and requests are added by later phases.
class FuelHomePage extends StatelessWidget {
  const FuelHomePage({super.key});

  /// Opens [location] on top of the home and reloads when it comes back: the
  /// session page ends with `go(fuelHome)`, which pops to this page without
  /// rebuilding it.
  static Future<void> _open(BuildContext context, String location) async {
    final cubit = context.read<FuelHomeCubit>();
    await context.push<void>(location);
    if (!cubit.isClosed) unawaited(cubit.load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('fuel.common.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<FuelHomeCubit, FuelHomeState>(
          builder: (context, state) {
            final active = state.active;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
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
                  onStart: () => _open(context, AppRouterName.fuelStart),
                ),
              ],
            );
          },
        ),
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
