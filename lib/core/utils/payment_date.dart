// lib/core/utils/payment_date.dart
//
// The app shows and stores payment dates as DD/MM/YYYY (for example 05/12/2026 = 5 December).
// The backend API expects YYYY-MM-DD. This is the only place that converts between them.

/// Converts a DD/MM/YYYY date to YYYY-MM-DD.
///
/// Returns null when [value] is not a real calendar date (for example 31/02/2026,
/// 30/13/2026, an empty string, or any other format). Never guesses: the day always
/// comes first, so 05/12/2026 is 5 December.
String? paymentDateToApi(String value) {
  final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(value.trim());
  if (match == null) return null;

  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);

  // DateTime rolls over invalid days (31 Feb becomes 3 March), so check the parts round-trip.
  final probe = DateTime.utc(year, month, day);
  if (probe.year != year || probe.month != month || probe.day != day) {
    return null;
  }

  final mm = month.toString().padLeft(2, '0');
  final dd = day.toString().padLeft(2, '0');
  return '$year-$mm-$dd';
}
