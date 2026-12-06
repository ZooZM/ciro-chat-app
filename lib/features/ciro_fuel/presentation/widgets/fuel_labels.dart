import 'package:easy_localization/easy_localization.dart';

import '../../domain/entities/fuel_enums.dart';

String fuelTypeLabel(FuelType type) => 'fuel.fuel_types.${type.name}'.tr();
