import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/fuel_enums.dart';
import 'fuel_labels.dart';
import 'person_avatar.dart';

/// A driver of the car, or an invitation that is still open or was declined.
/// The categories of the cars the driver drives show under the name (D-6).
class DriverTile extends StatelessWidget {
  const DriverTile({
    super.key,
    required this.person,
    this.categories = const [],
    this.invitation,
    this.busy = false,
    this.onRemove,
    this.onCancel,
  });

  final Person person;
  final List<OwnershipCategory> categories;

  /// Set for an invitation row; `null` for a driver.
  final DriverInvitation? invitation;
  final bool busy;
  final VoidCallback? onRemove;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final name = (person.name?.trim().isNotEmpty ?? false)
        ? person.name!
        : 'fuel.drivers.unknown'.tr();
    final inv = invitation;
    final subtitle = inv != null
        ? (inv.isPending
              ? 'fuel.drivers.pending'.tr()
              : 'fuel.drivers.rejected'.tr())
        : categories.isEmpty
        ? null
        : 'fuel.drivers.drives'.tr(
            namedArgs: {'categories': categories.map(ownershipLabel).join(', ')},
          );
    final action = inv == null ? onRemove : (inv.isPending ? onCancel : null);
    return Container(
      key: ValueKey('driver-${inv?.id ?? person.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(name: person.name, url: person.avatarUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        key: ValueKey('driver-status-${inv?.id ?? person.id}'),
                        style: TextStyle(
                          color: inv != null && !inv.isPending
                              ? AppColors.error
                              : AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (!busy && action != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                key: ValueKey('driver-action-${inv?.id ?? person.id}'),
                onPressed: action,
                child: Text(
                  inv == null
                      ? 'fuel.drivers.remove'.tr()
                      : 'fuel.drivers.cancel_invite'.tr(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
