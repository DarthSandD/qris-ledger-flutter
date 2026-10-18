/// Saku Rupiah formatting — the ONE place Rupiah text is parsed/formatted.
///
/// Indonesian format: dot (`.`) = thousand separator, comma (`,`) =
/// decimal separator, e.g. `1.000.000` and `1.500,5`. No `Rp` prefix here;
/// callers that display money add the prefix (see `formatIdr` in
/// `qris_parser.dart`, which delegates its grouping to [formatRupiah]).
///
/// Rules:
/// * Dots in input are always thousand separators, never decimals, so
///   pasting an already-formatted `1.000.000` stays `1.000.000`.
/// * The decimal part (after the first comma) is kept verbatim — digits
///   only, no grouping — so `1500,5` becomes `1.500,5`.
/// * [parseRupiah] is the single parsing helper every amount field uses.
///   It strips dots / spaces / `Rp`, turns the comma into a decimal point,
///   and truncates any decimal fraction to whole Rupiah.
library;

import 'package:flutter/services.dart';

/// Groups a digit string with dot thousand separators, no sign:
/// `1000000` -> `1.000.000`. Works for arbitrarily long input (no int
/// parsing, so a giant paste can never overflow inside the formatter).
String _groupDigits(String digits) {
  final parts = <String>[];
  var rest = digits;
  while (rest.length > 3) {
    parts.insert(0, rest.substring(rest.length - 3));
    rest = rest.substring(0, rest.length - 3);
  }
  parts.insert(0, rest);
  return parts.join('.');
}

/// Formats an integer as Indonesian grouped digits, no `Rp` prefix:
/// `1000000` -> `1.000.000`, `0` -> `0`, `-5000` -> `-5.000`.
String formatRupiah(int value) {
  final negative = value < 0;
  return '${negative ? '-' : ''}${_groupDigits(value.abs().toString())}';
}

/// Parses Indonesian Rupiah text to whole Rupiah. Accepts raw digits,
/// already-formatted text, `Rp` prefix, spaces, and a comma decimal:
/// `1.000.000` -> 1000000, `1.500,5` -> 1500 (fraction truncated),
/// `1000000` -> 1000000, `` -> 0, `0001000` -> 1000.
/// Anything unparsable -> 0 (never throws).
int parseRupiah(String s) {
  var t = s.trim();
  if (t.isEmpty) return 0;
  var negative = false;
  if (t.startsWith('-')) {
    negative = true;
    t = t.substring(1);
  } else if (t.startsWith('+')) {
    t = t.substring(1);
  }
  // Strip a leading "Rp" (any case) and surrounding spaces.
  t = t.replaceAll(RegExp(r'^(Rp|RP|rp)\s*'), '').trim();
  // Keep only digits + comma (decimal). Dots are thousand separators and
  // are dropped; any other stray characters are dropped too.
  final cleaned = t.replaceAll('.', '').replaceAll(RegExp(r'[^0-9,]'), '');
  if (cleaned.isEmpty) return 0;
  final comma = cleaned.indexOf(',');
  final intPart = comma == -1 ? cleaned : cleaned.substring(0, comma);
  // Any fraction after the comma is truncated to whole Rupiah
  // (e.g. `1.500,5` -> 1500), so fraction digits are dropped here.
  final digits = intPart.replaceFirst(RegExp(r'^0+'), '');
  final value = digits.isEmpty ? 0 : int.tryParse(digits) ?? 0;
  return negative ? -value : value;
}

/// Parses Indonesian Rupiah text to a double, keeping the decimal
/// fraction (e.g. `1.500,5` -> 1500.5). Amount fields that store whole
/// Rupiah should use [parseRupiah] instead; this exists for the rare
/// caller that needs the fraction (none today — kept for completeness
/// so no caller re-invents comma handling).
double parseRupiahDouble(String s) {
  var t = s.trim();
  if (t.isEmpty) return 0;
  var negative = false;
  if (t.startsWith('-')) {
    negative = true;
    t = t.substring(1);
  } else if (t.startsWith('+')) {
    t = t.substring(1);
  }
  t = t.replaceAll(RegExp(r'^(Rp|RP|rp)\s*'), '').trim();
  final cleaned = t.replaceAll('.', '').replaceAll(RegExp(r'[^0-9,]'), '');
  if (cleaned.isEmpty) return 0;
  final comma = cleaned.indexOf(',');
  final intPart = comma == -1 ? cleaned : cleaned.substring(0, comma);
  final fracPart =
      comma == -1 ? '' : cleaned.substring(comma + 1).replaceAll(',', '');
  final normalized =
      '${intPart.isEmpty ? '0' : intPart}${fracPart.isEmpty ? '' : '.$fracPart'}';
  final value = double.tryParse(normalized) ?? 0;
  return negative ? -value : value;
}

/// Formats Rupiah while the user types.
///
/// `1000` -> `1.000`, `1000000` -> `1.000.000`, `1500,5` -> `1.500,5`.
/// Handles typing, deleting (including deleting a separator), pasting
/// raw or already-formatted text, empty input, and leading zeros.
/// The cursor is kept sane: it stays after the same number of digits
/// (plus the decimal comma, if any) as before the edit, so editing at
/// the end feels natural and the cursor never jumps to the start.
///
/// Set [allowDecimal] false for fields that take whole Rupiah only —
/// a typed comma is then dropped instead of kept.
class ThousandSeparatorInputFormatter extends TextInputFormatter {
  const ThousandSeparatorInputFormatter({this.allowDecimal = true});
  final bool allowDecimal;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue.copyWith(text: '');

    var negative = false;
    var body = text;
    if (body.startsWith('-')) {
      negative = true;
      body = body.substring(1);
    } else if (body.startsWith('+')) {
      body = body.substring(1);
    }

    // Split integer / decimal on the FIRST comma. Dots are separators.
    final commaIdx = body.indexOf(',');
    var intRaw = commaIdx == -1 ? body : body.substring(0, commaIdx);
    var fracRaw =
        commaIdx == -1 ? '' : body.substring(commaIdx + 1).replaceAll(',', '');
    intRaw = intRaw.replaceAll(RegExp(r'[^0-9]'), '');
    fracRaw = fracRaw.replaceAll(RegExp(r'[^0-9]'), '');
    // Strip leading zeros, but keep one zero so "0" / "000" -> "0".
    intRaw = intRaw.replaceFirst(RegExp(r'^0+'), '');
    if (intRaw.isEmpty) intRaw = '0';
    // A lone comma (",5" or ",") still shows a leading zero.
    final hasDecimal = allowDecimal && commaIdx != -1;

    final formattedInt = _groupDigits(intRaw);
    final formatted =
        '${negative ? '-' : ''}$formattedInt${hasDecimal ? ',$fracRaw' : ''}';

    // Cursor: count digits (+ the decimal comma, if the cursor is past
    // it) before the cursor in the RAW new text, then place the cursor
    // after that many digits (+ comma) in the formatted text.
    var cursor = newValue.selection.baseOffset;
    if (cursor < 0) cursor = text.length;
    if (cursor > text.length) cursor = text.length;
    final beforeCursor = text.substring(0, cursor);
    var digitsBefore = beforeCursor.replaceAll(RegExp(r'[^0-9]'), '').length;
    // Leading zeros the user typed before the cursor don't survive
    // formatting; subtract them so the cursor never lands past the
    // integer part.
    final intBeforeCursor = beforeCursor.contains(',')
        ? beforeCursor.substring(0, beforeCursor.indexOf(','))
        : beforeCursor;
    final intDigitsBefore = intBeforeCursor.replaceAll(RegExp(r'[^0-9]'), '');
    final strippedZeros = intDigitsBefore.length -
        intDigitsBefore.replaceFirst(RegExp(r'^0+'), '').length;
    if (digitsBefore > 0) digitsBefore -= strippedZeros;
    if (digitsBefore < 0) digitsBefore = 0;
    final pastComma = hasDecimal &&
        beforeCursor.contains(',') &&
        beforeCursor.indexOf(',') < cursor;

    final newOffset = _cursorOffset(formatted, digitsBefore, pastComma);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newOffset),
    );
  }

  /// Offset in [formatted] just after [digitsBefore] digits, plus just
  /// after the decimal comma when [pastComma] is true.
  int _cursorOffset(String formatted, int digitsBefore, bool pastComma) {
    if (digitsBefore <= 0) {
      // Cursor was before the first significant digit (or inside
      // stripped leading zeros): start of the number.
      return formatted.startsWith('-') ? 1 : 0;
    }
    var seen = 0;
    var seenComma = false;
    for (var i = 0; i < formatted.length; i++) {
      final ch = formatted[i];
      if (ch == ',') {
        seenComma = true;
        if (pastComma && seen >= digitsBefore) return i + 1;
        continue;
      }
      if (RegExp(r'[0-9]').hasMatch(ch)) {
        seen++;
        // When the cursor is past the comma, digitsBefore counts ALL
        // digits before the cursor (integer + fraction), so the digit
        // where seen reaches digitsBefore is exactly where the cursor
        // belongs — but only once the comma itself has been passed.
        if (seen >= digitsBefore && (!pastComma || seenComma)) return i + 1;
      }
    }
    return formatted.length;
  }
}
