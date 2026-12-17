/// What the owner sees of a tag UID (FR-069): its last [length] characters,
/// upper-case. The full UID is never shown or stored; it starts fueling.
/// `null` for no tag.
String? tagSuffix(String? tagId, {int length = 4}) {
  final id = tagId?.trim().toUpperCase() ?? '';
  if (id.isEmpty) return null;
  return id.length <= length ? id : id.substring(id.length - length);
}
