/// GS1 DataBar Omnidirectional (ISO/IEC 24724), which the barcode package does
/// not have.
///
/// Returns the widths of the 46 spaces and bars in modules, starting with a
/// space. They add up to 96. [gtin] is 14 digits including the check digit,
/// which the symbol leaves out because it has its own check.
List<int> gs1DataBarWidths(String gtin) {
  final value = int.parse(gtin.substring(0, 13));
  final left = value ~/ 4537077;
  final right = value % 4537077;
  final characters = [
    _outer(left ~/ 1597),
    _inner(left % 1597),
    _outer(right ~/ 1597),
    _inner(right % 1597),
  ];

  // Each element is weighted by the next power of 3.
  var check = 0;
  var weight = 1;
  for (final character in characters) {
    for (final width in character) {
      check += weight * width;
      weight = weight * 3 % 79;
    }
  }
  check %= 79;
  // Two finder combinations are not allowed, because they look like others.
  if (check >= 8) check++;
  if (check >= 72) check++;

  return [
    1,
    1,
    ...characters[0],
    ..._finders[check ~/ 9],
    ...characters[1].reversed,
    ...characters[3],
    ..._finders[check % 9].reversed,
    ...characters[2].reversed,
    1,
    1,
  ];
}

typedef _Group = ({
  int from,
  int evenCount,
  int oddModules,
  int oddWidest,
  int evenModules,
  int evenWidest,
});

List<int> _outer(int value) {
  const groups = <_Group>[
    (
      from: 2715,
      evenCount: 126,
      oddModules: 4,
      oddWidest: 1,
      evenModules: 12,
      evenWidest: 8,
    ),
    (
      from: 2015,
      evenCount: 70,
      oddModules: 6,
      oddWidest: 3,
      evenModules: 10,
      evenWidest: 6,
    ),
    (
      from: 961,
      evenCount: 34,
      oddModules: 8,
      oddWidest: 4,
      evenModules: 8,
      evenWidest: 5,
    ),
    (
      from: 161,
      evenCount: 10,
      oddModules: 10,
      oddWidest: 6,
      evenModules: 6,
      evenWidest: 3,
    ),
    (
      from: 0,
      evenCount: 1,
      oddModules: 12,
      oddWidest: 8,
      evenModules: 4,
      evenWidest: 1,
    ),
  ];
  final g = groups.firstWhere((g) => value >= g.from);
  final rest = value - g.from;
  return _interleave(
    _widths(rest ~/ g.evenCount, g.oddModules, g.oddWidest),
    _widths(rest % g.evenCount, g.evenModules, g.evenWidest, oneNarrow: true),
  );
}

List<int> _inner(int value) {
  const groups = [
    (from: 1516, oddCount: 81, oddModules: 11, oddWidest: 8, evenWidest: 1),
    (from: 1036, oddCount: 48, oddModules: 9, oddWidest: 6, evenWidest: 3),
    (from: 336, oddCount: 20, oddModules: 7, oddWidest: 4, evenWidest: 5),
    (from: 0, oddCount: 4, oddModules: 5, oddWidest: 2, evenWidest: 7),
  ];
  final g = groups.firstWhere((g) => value >= g.from);
  final rest = value - g.from;
  return _interleave(
    _widths(rest % g.oddCount, g.oddModules, g.oddWidest, oneNarrow: true),
    _widths(rest ~/ g.oddCount, 15 - g.oddModules, g.evenWidest),
  );
}

List<int> _interleave(List<int> odd, List<int> even) => [
  for (var i = 0; i < 4; i++) ...[odd[i], even[i]],
];

/// The [index]th way, in counting order, to split [modules] over 4 elements of
/// at most [widest]. With [oneNarrow], at least one of them is 1 wide.
List<int> _widths(
  int index,
  int modules,
  int widest, {
  bool oneNarrow = false,
}) {
  var left = index;
  for (var a = 1; a <= widest; a++) {
    for (var b = 1; b <= widest; b++) {
      for (var c = 1; c <= widest; c++) {
        final d = modules - a - b - c;
        if (d < 1 || d > widest) continue;
        if (oneNarrow && a > 1 && b > 1 && c > 1 && d > 1) continue;
        if (left-- == 0) return [a, b, c, d];
      }
    }
  }
  throw RangeError.index(index, null, 'index');
}

const _finders = [
  [3, 8, 2, 1, 1],
  [3, 5, 5, 1, 1],
  [3, 3, 7, 1, 1],
  [3, 1, 9, 1, 1],
  [2, 7, 4, 1, 1],
  [2, 5, 6, 1, 1],
  [2, 3, 8, 1, 1],
  [1, 5, 7, 1, 1],
  [1, 3, 9, 1, 1],
];
