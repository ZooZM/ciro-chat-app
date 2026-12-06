import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../bloc/invite_driver_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/person_avatar.dart';

/// Pick one of your Ciro contacts and invite them to the car (R26). The
/// owner, the car's drivers and people already invited are not listed.
class InviteDriverPage extends StatelessWidget {
  const InviteDriverPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<InviteDriverCubit>();
    return BlocConsumer<InviteDriverCubit, InviteDriverState>(
      listenWhen: (a, b) => a.sentCount != b.sentCount,
      listener: (context, state) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'fuel.drivers.sent'.tr(
                namedArgs: {'name': state.lastInvitedName ?? ''},
              ),
            ),
          ),
        );
      },
      builder: (context, state) {
        final visible = state.visible;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: Text('fuel.drivers.invite_title'.tr())),
          body: FuelPageText(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: TextField(
                    key: const ValueKey('invite-search'),
                    onChanged: cubit.search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'fuel.drivers.search'.tr(),
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: FuelErrorText(state.error!),
                  ),
                Expanded(
                  child: state.loading
                      ? const Center(child: CircularProgressIndicator())
                      : state.contactsDenied || state.contactsFailed
                      ? _Problem(
                          denied: state.contactsDenied,
                          onRetry: cubit.loadContacts,
                        )
                      : visible.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'fuel.drivers.no_contacts'.tr(),
                              key: const ValueKey('invite-empty'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final c = visible[i];
                            final sending = state.sendingId == c.userId;
                            return Container(
                              key: ValueKey('candidate-${c.userId}'),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  PersonAvatar(
                                    name: c.name,
                                    url: c.avatarUrl,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (c.phone.isNotEmpty)
                                          Text(
                                            c.phone,
                                            style: const TextStyle(
                                              color: AppColors.textSecondary,
                                              fontSize: 13,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  FilledButton(
                                    key: ValueKey('invite-${c.userId}'),
                                    onPressed: state.sendingId == null
                                        ? () => cubit.invite(c)
                                        : null,
                                    child: Text(
                                      sending
                                          ? 'fuel.drivers.sending'.tr()
                                          : 'fuel.drivers.send'.tr(),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.denied, required this.onRetry});

  final bool denied;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              denied
                  ? 'fuel.drivers.contacts_denied'.tr()
                  : 'fuel.drivers.contacts_failed'.tr(),
              key: const ValueKey('contacts-problem'),
              textAlign: TextAlign.center,
            ),
            TextButton(
              key: const ValueKey('contacts-retry'),
              onPressed: onRetry,
              child: Text('fuel.common.retry'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
