import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/driver_invitation_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/owner_drivers_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const car = {
    'id': 'c1',
    'brand': 'Toyota',
    'model': 'Camry',
    'licensePlate': 'ABC1234',
    'fuelType': 'gasoline_95',
    'image': '/uploads/c.jpg',
  };

  Map<String, dynamic> base({
    String status = 'sent',
    Map<String, dynamic> extra = const {},
  }) => {
    'id': 'i1',
    'ownerId': 'o1',
    'driverId': 'd1',
    'status': status,
    'createdAt': '2026-05-01T08:00:00.000Z',
    'updatedAt': '2026-05-01T08:00:05.000Z',
    ...extra,
  };

  test('the POST result and GET /:id carry only ids', () {
    final i = DriverInvitationModel.fromJson(
      base(extra: {'carId': 'c1'}),
      direction: InvitationDirection.sent,
    );
    expect(i.carId, 'c1');
    expect(i.ownerId, 'o1');
    expect(i.driverId, 'd1');
    expect(i.status, InvitationStatus.sent);
    expect(i.isPending, isTrue);
    expect(i.car, isNull);
    expect(i.counterpart, isNull);
  });

  test('/received has the owner populated: the owner is the counterpart', () {
    final i = DriverInvitationModel.fromJson(
      base(
        extra: {
          'car': car,
          'owner': {'id': 'o1', 'name': 'Layla', 'avatarUrl': '/a.png'},
        },
      ),
      direction: InvitationDirection.received,
    );
    expect(i.counterpart?.name, 'Layla');
    expect(i.counterpart?.avatarUrl, '/a.png');
    expect(i.carId, 'c1');
    expect(i.car?.brand, 'Toyota');
    expect(i.car?.fuelType, FuelType.gasoline95);
  });

  test('/sent has the driver populated: the driver is the counterpart', () {
    final i = DriverInvitationModel.fromJson(
      base(
        status: 'rejected',
        extra: {
          'car': car,
          'driver': {'id': 'd1', 'name': 'Omar'},
        },
      ),
      direction: InvitationDirection.sent,
    );
    expect(i.counterpart?.name, 'Omar');
    expect(i.status, InvitationStatus.rejected);
    expect(i.isPending, isFalse);
  });

  test('a row keeps everything, including the car and the counterpart', () {
    final i = DriverInvitationModel.fromJson(
      base(
        status: 'accepted',
        extra: {
          'car': car,
          'owner': {'id': 'o1', 'name': 'Layla'},
        },
      ),
      direction: InvitationDirection.received,
    );
    final back = DriverInvitationModel.fromRow(DriverInvitationModel.toRow(i));
    expect(back, i);
  });

  test('OwnerDriversResponseDto lists the driver ids', () {
    expect(
      OwnerDriversModel.driverIds({
        'id': 'od1',
        'ownerId': 'o1',
        'driverIds': ['d1', 'd2'],
      }),
      ['d1', 'd2'],
    );
    expect(OwnerDriversModel.driverIds({'id': 'od1'}), isEmpty);
  });

  test('/cars/driving: the owner name and photo, and the driver relation', () {
    final c = CarModel.fromJson({
      'id': 'c9',
      'brand': 'Kia',
      'model': 'Rio',
      'licensePlate': 'JKL1111',
      'vehicleCategory': 'sedan',
      'fuelType': 'gasoline_91',
      'lifeTimeKilometers': 10,
      'tankCapacity': 40,
      'isActive': true,
      'nfcId': 'AA',
      'owner': {'id': 'o9', 'name': 'Layla', 'avatarUrl': '/l.png'},
      'drivers': [
        {'id': 'me'},
      ],
      'updatedAt': '2026-05-01T08:00:00.000Z',
    }, relation: CarRelation.driver);
    expect(c.relation, CarRelation.driver);
    expect(c.ownerId, 'o9');
    expect(c.owner?.name, 'Layla');
    expect(c.owner?.avatarUrl, '/l.png');
    expect(c.driverIds, ['me']);
  });

  test('the B-07 response is a CarResponseDto with the driver gone', () {
    final c = CarModel.fromJson({
      'id': 'c1',
      'ownerId': 'o1',
      'brand': 'Toyota',
      'model': 'Camry',
      'licensePlate': 'ABC1234',
      'vehicleCategory': 'sedan',
      'lifeTimeKilometers': 1,
      'isActive': true,
      'driverIds': <String>[],
      'updatedAt': '2026-05-01T08:00:00.000Z',
    });
    expect(c.driverIds, isEmpty);
  });
}
