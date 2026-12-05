enum SpendingCategory {
  foodDining('food_dining'),
  groceries('groceries'),
  transport('transport'),
  entertainment('entertainment'),
  gaming('gaming'),
  shopping('shopping'),
  online('online'),
  education('education'),
  health('health'),
  gambling('gambling'),
  alcoholTobacco('alcohol_tobacco'),
  adult('adult');

  const SpendingCategory(this.wireName);

  final String wireName;

  static const List<SpendingCategory> alwaysBlocked = [
    gambling,
    alcoholTobacco,
    adult,
  ];

  static List<SpendingCategory> get blockable =>
      values.where((c) => !c.isAlwaysBlocked).toList(growable: false);

  bool get isAlwaysBlocked => alwaysBlocked.contains(this);

  static SpendingCategory? fromWire(String? value) {
    if (value == null) return null;
    for (final c in values) {
      if (c.wireName == value) return c;
    }
    return null;
  }
}
