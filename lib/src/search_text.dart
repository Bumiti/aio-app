// The source text remains untouched for display and storage.
const _groups = [
  'aáàảãạâấầẩẫậăắằẳẵặ',
  'eéèẻẽẹêếềểễệ',
  'iíìỉĩị',
  'oóòỏõọôốồổỗộơớờởỡợ',
  'uúùủũụưứừửữự',
  'yýỳỷỹỵ',
  'dđ',
];
final _letters = {
  for (final group in _groups)
    for (final letter in group.runes) letter: group.codeUnitAt(0),
};
final _spaces = RegExp(r'\s+');

String searchText(String value) => String.fromCharCodes(
  value
      .toLowerCase()
      .runes
      .where((r) => r < 0x300 || r > 0x36f)
      .map((r) => _letters[r] ?? r),
).trim().replaceAll(_spaces, ' ');
