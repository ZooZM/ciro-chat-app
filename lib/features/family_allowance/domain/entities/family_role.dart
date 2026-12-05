import 'package:equatable/equatable.dart';

import 'child_summary.dart';
import 'money.dart';

enum FamilyRole {
  none('none'),
  parent('parent'),
  child('child');

  const FamilyRole(this.wireName);

  final String wireName;

  static FamilyRole fromWire(String? value) {
    for (final r in values) {
      if (r.wireName == value) return r;
    }
    return none;
  }
}

class FamilyMember extends Equatable {
  final String id;
  final String name;
  final String? phone;
  final String? avatarUrl;

  const FamilyMember({
    required this.id,
    required this.name,
    this.phone,
    this.avatarUrl,
  });

  @override
  List<Object?> get props => [id, name, phone, avatarUrl];
}

class FamilyState extends Equatable {
  final FamilyRole role;
  final FamilyMember? parent;
  final List<ChildListItem> children;
  final DateTime? syncedAt;

  const FamilyState({
    required this.role,
    this.parent,
    this.children = const [],
    this.syncedAt,
  });

  static const FamilyState empty = FamilyState(role: FamilyRole.none);

  @override
  List<Object?> get props => [role, parent, children, syncedAt];
}

/// The signed-in user's own shared Ciro wallet (FR-026).
class ParentWallet extends Equatable {
  final String accountId;
  final Money balance;
  final bool frozen;
  final DateTime? syncedAt;

  const ParentWallet({
    required this.accountId,
    required this.balance,
    this.frozen = false,
    this.syncedAt,
  });

  @override
  List<Object?> get props => [accountId, balance, frozen, syncedAt];
}
