enum PhotoSource { camera, gallery }

/// Picks a car photo (JPEG, long side ≤ 1,600 px, quality 85). `null` when
/// the user cancels or the permission is refused.
abstract interface class CarPhotoPicker {
  Future<String?> pick(PhotoSource source);
}
