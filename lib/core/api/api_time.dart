/// "2026-12-07 10:30:00.0" (UTC, no zone) → local time. The API sends
/// UTC without a zone, like the web assumes (`${date}Z`).
DateTime? parseApiTime(Object? v) {
  if (v is! String || v.isEmpty) return null;
  var s = v.trim().replaceFirst(' ', 'T');
  // A date alone ("2026-12-07") is that local day; "2026-12-07Z" won't parse.
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return DateTime.tryParse(s);
  final zoned = s.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(s);
  if (!zoned) s = '${s}Z';
  return DateTime.tryParse(s)?.toLocal();
}

/// "2026-12-07" for a local day.
String apiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
