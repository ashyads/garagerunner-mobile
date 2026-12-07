/// Customer, pet and staff names in Title Case, the one way the app shows
/// them: "rohan mehta" and "ROHAN MEHTA" both become "Rohan Mehta".
///
/// Words someone typed in mixed case are kept as typed ("McDonald",
/// "DeSouza"), and each part of a hyphenated or apostrophe name is
/// capitalised ("Mary-Jane", "O'Brien"). Extra spaces are collapsed.
String titleName(String raw) {
  final s = raw.replaceAll('Â­', '').replaceAll('­', '').trim();
  if (s.isEmpty) return s;
  return s.split(RegExp(r'\s+')).map(_word).join(' ');
}

String _word(String w) {
  final buf = StringBuffer();
  var part = StringBuffer();
  void flush() {
    buf.write(_part(part.toString()));
    part = StringBuffer();
  }

  for (final ch in w.split('')) {
    if (ch == '-' || ch == "'" || ch == '’' || ch == '.' || ch == '(') {
      flush();
      buf.write(ch);
    } else {
      part.write(ch);
    }
  }
  flush();
  return buf.toString();
}

String _part(String p) {
  if (p.isEmpty) return p;
  final lower = p.toLowerCase();
  final upper = p.toUpperCase();
  // Mixed case was typed on purpose; leave it.
  if (p != lower && p != upper) return p;
  return upper[0] + lower.substring(1);
}
