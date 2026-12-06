import 'pump_checks.dart';

/// Does [balanceHalalas] cover a full tank at the published price (FR-016)?
bool coversFullTank(int balanceHalalas, int capacityMl, int priceMilli) =>
    balanceHalalas >= totalHalalasFor(capacityMl, priceMilli);
