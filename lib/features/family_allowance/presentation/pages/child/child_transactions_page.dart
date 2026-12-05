import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../bloc/child_allowance_cubit.dart';
import '../../widgets/activity_list_view.dart';

/// The child's full activity list with pagination (US4, FR-070). Declined
/// purchases show their reason. Needs a [ChildAllowanceCubit] above it.
class ChildTransactionsPage extends StatelessWidget {
  const ChildTransactionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('allowance.activity.title'.tr())),
      body: BlocBuilder<ChildAllowanceCubit, ChildAllowanceState>(
        builder: (context, state) {
          final cubit = context.read<ChildAllowanceCubit>();
          return ActivityListView(
            items: state.transactions,
            hasMore: state.hasMoreTransactions,
            loadingMore: state.loadingMore,
            isOffline: state.isOffline,
            syncedAt: state.syncedAt,
            errorCode: state.errorCode,
            onRefresh: cubit.refresh,
            onLoadMore: cubit.loadMore,
          );
        },
      ),
    );
  }
}
