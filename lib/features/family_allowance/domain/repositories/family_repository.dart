import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:fpdart/fpdart.dart';

import '../entities/child_summary.dart';
import '../entities/family_role.dart';
import '../entities/link_code.dart';
import '../entities/money.dart';

abstract class FamilyRepository {
  /// Cached role, parent and children (drives the wallet entry point).
  Stream<FamilyState> watchFamilyState();

  Stream<List<ChildListItem>> watchChildren();

  Future<FamilyState> getCachedFamilyState();

  /// `GET /family/me` → cache.
  Future<Either<Failure, FamilyState>> refresh();

  Future<Either<Failure, LinkCode>> createLinkCode();

  /// Falls back here when the `familyLinkClaimed` socket event was missed.
  /// The returned code carries `state` and `claimedBy`; `code` may be empty.
  Future<Either<Failure, LinkCode>> getCurrentLinkCode();

  Future<Either<Failure, Unit>> cancelLinkCode();

  Future<Either<Failure, LinkPreview>> previewLinkCode(String code);

  Future<Either<Failure, Unit>> claimLinkCode(String code);

  /// Parent confirms the claimed child; the child row lands in the cache.
  Future<Either<Failure, ChildListItem>> confirmLink();

  /// US8: unlinks the child. Returns the balance that went back to the parent.
  /// Online-only (constitution III); the child's cached rows are removed.
  Future<Either<Failure, Money>> unlinkChild(String childId);

  /// `familyLinkClaimed` events for the parent's QR screen.
  Stream<LinkClaim> watchLinkClaims();
}
