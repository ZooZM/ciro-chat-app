/// Calendar months in Asia/Riyadh (UTC+3, no daylight saving). A month is
/// the `DateTime.utc(year, month)` that names it.
const Duration riyadhOffset = Duration(hours: 3);

/// The Riyadh calendar month [instant] falls in.
DateTime riyadhMonthOf(DateTime instant) {
  final r = instant.toUtc().add(riyadhOffset);
  return DateTime.utc(r.year, r.month);
}

bool inRiyadhMonth(DateTime instant, DateTime month) =>
    riyadhMonthOf(instant) == DateTime.utc(month.year, month.month);
