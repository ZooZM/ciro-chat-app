import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../contacts/data/contacts_service.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/drivers_repository.dart';

/// A Ciro user from the owner's contacts.
class InviteCandidate extends Equatable {
  const InviteCandidate({
    required this.userId,
    required this.name,
    this.avatarUrl = '',
    this.phone = '',
  });

  final String userId;
  final String name;
  final String avatarUrl;
  final String phone;

  @override
  List<Object?> get props => [userId, name, avatarUrl, phone];
}

class InviteDriverState extends Equatable {
  const InviteDriverState({
    this.contacts = const [],
    this.loading = true,
    this.contactsDenied = false,
    this.contactsFailed = false,
    this.query = '',
    this.hiddenIds = const {},
    this.sendingId,
    this.error,
    this.sentCount = 0,
    this.lastInvitedName,
  });

  final List<InviteCandidate> contacts;
  final bool loading;

  /// The contacts permission was refused.
  final bool contactsDenied;

  /// The contacts could not be synced (usually: no network).
  final bool contactsFailed;
  final String query;

  /// The owner, the car's drivers and people already invited (FR-070).
  final Set<String> hiddenIds;
  final String? sendingId;
  final FuelErrorCode? error;

  /// Counts the invitations sent here; the page shows a message on each.
  final int sentCount;
  final String? lastInvitedName;

  /// Contacts to show: not hidden, and matching the search.
  List<InviteCandidate> get visible {
    final q = query.trim().toLowerCase();
    return [
      for (final c in contacts)
        if (!hiddenIds.contains(c.userId) &&
            (q.isEmpty ||
                c.name.toLowerCase().contains(q) ||
                c.phone.contains(q)))
          c,
    ];
  }

  InviteDriverState copyWith({
    List<InviteCandidate>? contacts,
    bool? loading,
    bool? contactsDenied,
    bool? contactsFailed,
    String? query,
    Set<String>? hiddenIds,
    String? sendingId,
    bool clearSending = false,
    FuelErrorCode? error,
    bool clearError = false,
    int? sentCount,
    String? lastInvitedName,
  }) => InviteDriverState(
    contacts: contacts ?? this.contacts,
    loading: loading ?? this.loading,
    contactsDenied: contactsDenied ?? this.contactsDenied,
    contactsFailed: contactsFailed ?? this.contactsFailed,
    query: query ?? this.query,
    hiddenIds: hiddenIds ?? this.hiddenIds,
    sendingId: clearSending ? null : (sendingId ?? this.sendingId),
    error: clearError ? null : (error ?? this.error),
    sentCount: sentCount ?? this.sentCount,
    lastInvitedName: lastInvitedName ?? this.lastInvitedName,
  );

  @override
  List<Object?> get props => [
    contacts,
    loading,
    contactsDenied,
    contactsFailed,
    query,
    hiddenIds,
    sendingId,
    error,
    sentCount,
    lastInvitedName,
  ];
}

/// Pick a Ciro contact and invite them to one car (R26). Sending is
/// online-only.
@injectable
class InviteDriverCubit extends Cubit<InviteDriverState> {
  InviteDriverCubit(this._contacts, this._drivers, this._cars)
    : super(const InviteDriverState());

  final ContactsService _contacts;
  final DriversRepository _drivers;
  final CarsRepository _cars;

  StreamSubscription<Car?>? _carSub;
  StreamSubscription<List<DriverInvitation>>? _sentSub;
  String? _carId;
  Car? _car;
  List<DriverInvitation> _sent = const [];

  Future<void> open(String carId) async {
    _carId = carId;
    _carSub = _cars.watchCar(carId).listen((c) {
      _car = c;
      _recomputeHidden();
    });
    _sentSub = _drivers.watchSent().listen((list) {
      _sent = list;
      _recomputeHidden();
    });
    await loadContacts();
  }

  void _recomputeHidden() {
    if (isClosed) return;
    final car = _car;
    final hidden = <String>{
      if (car != null) car.ownerId,
      if (car != null) ...car.driverIds,
      for (final i in _sent)
        if (i.carId == _carId && i.isPending) i.driverId,
    };
    emit(state.copyWith(hiddenIds: hidden));
  }

  Future<void> loadContacts() async {
    emit(
      state.copyWith(
        loading: true,
        contactsDenied: false,
        contactsFailed: false,
      ),
    );
    try {
      final sessions = await _contacts.syncContacts();
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          contacts: [
            for (final s in sessions)
              InviteCandidate(
                userId: s.id,
                name: s.name,
                avatarUrl: s.avatarUrl,
                phone: s.phoneNumber,
              ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('[InviteDriverCubit] contacts failed: $e');
      if (isClosed) return;
      final denied = e.toString().toLowerCase().contains('permission');
      emit(
        state.copyWith(
          loading: false,
          contactsDenied: denied,
          contactsFailed: !denied,
        ),
      );
    }
  }

  void search(String query) => emit(state.copyWith(query: query));

  Future<void> invite(InviteCandidate who) async {
    final carId = _carId;
    if (carId == null || state.sendingId != null) return;
    emit(state.copyWith(sendingId: who.userId, clearError: true));
    final result = await _drivers.invite(carId: carId, driverId: who.userId);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(clearSending: true, error: f.code)),
      (_) => emit(
        state.copyWith(
          clearSending: true,
          sentCount: state.sentCount + 1,
          lastInvitedName: who.name,
        ),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _carSub?.cancel();
    await _sentSub?.cancel();
    return super.close();
  }
}
