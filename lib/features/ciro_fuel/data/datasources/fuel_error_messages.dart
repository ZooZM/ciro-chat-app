/// The backend's exact error messages (contracts/rest-api.md §1 and §11).
/// A test fails when one of these stops appearing in the backend source.
class FuelErrorMessages {
  FuelErrorMessages._();

  static const carNotFound = 'Car not found';
  static const noStationNearby =
      'No station exists within 10 meters of this location';
  static const stationInactive = 'Station is not active';
  static const notCarDriver = 'Driver is not assigned to this car';
  static const carFuelTypeMissing = 'Car fuel type is not configured';
  static const carTankMissing = 'Car tank capacity is not configured';
  static const carBusy = 'This car already has an active verification session';
  static const sessionExpired = 'Payment verification session expired';
  static const stepOutOfOrder = 'Payment verification step is out of order';
  static const alreadyComplete = 'Payment verification is already complete';
  static const changedRetry = 'Payment verification changed; retry';
  static const evidenceMissing = 'Required verification evidence is missing';
  static const verificationNotFound = 'Payment verification not found';
  static const pricesUnavailable = 'Fuel prices are unavailable';
  static const priceNotConfigured =
      'Fuel price is not configured for this fuel type';
  static const tankLevelTooHigh = 'Current tank level cannot exceed';
  static const imageRequired = 'Image file is required';
  static const imageUnsupported = 'Unsupported image type';
  static const imageContentMismatch =
      'File content does not match a supported image type';
  static const fileTooLarge = 'File too large';
  static const checkoutEmailRequired =
      'An email address is required to start an EdfaPay checkout';
  static const checkoutProfileIncomplete =
      'A name and phone number are required to start an EdfaPay checkout';
  static const checkoutUncertain =
      'EdfaPay checkout outcome is unknown; check the payment status';
  static const checkoutRejected = 'EdfaPay rejected checkout initialization';
  static const checkoutNotConfigured = 'EdfaPay checkout is not configured';
  static const transactionNotFound = 'Fuel transaction not found';
  static const paymentNotFound = 'Payment order not found';
  static const idempotencyDifferentAmount =
      'Idempotency key was already used with a different amount';
  static const checkoutInProgress =
      'Checkout initialization is already in progress for this idempotency key';

  static const inviteAnswered = 'Driver invitation already';
  static const ownerDriversNotFound = 'Owner drivers not found';

  static const all = <String>[
    carNotFound,
    noStationNearby,
    stationInactive,
    notCarDriver,
    carFuelTypeMissing,
    carTankMissing,
    carBusy,
    sessionExpired,
    stepOutOfOrder,
    alreadyComplete,
    changedRetry,
    evidenceMissing,
    verificationNotFound,
    pricesUnavailable,
    priceNotConfigured,
    tankLevelTooHigh,
    imageRequired,
    imageUnsupported,
    imageContentMismatch,
    checkoutEmailRequired,
    checkoutProfileIncomplete,
    checkoutUncertain,
    checkoutRejected,
    checkoutNotConfigured,
    transactionNotFound,
    paymentNotFound,
    idempotencyDifferentAmount,
    checkoutInProgress,
    inviteAnswered,
    ownerDriversNotFound,
  ];
}
