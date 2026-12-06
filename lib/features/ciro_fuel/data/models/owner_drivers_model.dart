import 'fuel_json.dart';

/// `OwnerDriversResponseDto`: the ids of every driver of one owner.
class OwnerDriversModel {
  OwnerDriversModel._();

  static List<String> driverIds(Map<String, dynamic> json) =>
      readStringList(json['driverIds']);
}
