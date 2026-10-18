/// Tests for the Indonesian thousand-separator formatter (v2.3.0):
/// `format/rupiah.dart` — typing, deleting, pasting, decimals, empty,
/// leading zeros, parsing, and a widget test proving a real amount
/// field shows dots as the user types.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/format/rupiah.dart';

const _fmt = ThousandSeparatorInputFormatter();

/// Applies [_fmt] as if the user produced [newText] with the cursor at
/// [cursor] (defaults to end of text).
TextEditingValue _apply(String oldText, String newText, [int? cursor]) {
  final offset = cursor ?? newText.length;
  return _fmt.formatEditUpdate(
    TextEditingValue(text: oldText),
    TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: offset),
    ),
  );
}

void main() {
  group('formatRupiah', () {
    test('groups thousands with dots, no Rp prefix', () {
      expect(formatRupiah(0), '0');
      expect(formatRupiah(1000), '1.000');
      expect(formatRupiah(25000), '25.000');
      expect(formatRupiah(1000000), '1.000.000');
      expect(formatRupiah(123456789), '123.456.789');
    });
    test('negative keeps the minus sign', () {
      expect(formatRupiah(-5000), '-5.000');
    });
  });

  group('parseRupiah', () {
    test('raw, formatted, Rp-prefixed, and empty', () {
      expect(parseRupiah(''), 0);
      expect(parseRupiah('1000000'), 1000000);
      expect(parseRupiah('1.000.000'), 1000000);
      expect(parseRupiah('Rp 1.000'), 1000);
      expect(parseRupiah(' 25.000 '), 25000);
    });
    test('comma decimal truncates to whole Rupiah', () {
      expect(parseRupiah('1.500,5'), 1500);
      expect(parseRupiah('1500,99'), 1500);
    });
    test('leading zeros and junk', () {
      expect(parseRupiah('0001000'), 1000);
      expect(parseRupiah('abc'), 0);
      expect(parseRupiah('-5.000'), -5000);
    });
  });

  group('ThousandSeparatorInputFormatter — typing', () {
    test('1000 -> 1.000, cursor stays at end', () {
      final out = _apply('100', '1000');
      expect(out.text, '1.000');
      expect(out.selection.baseOffset, 5);
    });
    test('1000000 -> 1.000.000', () {
      final out = _apply('100000', '1000000');
      expect(out.text, '1.000.000');
      expect(out.selection.baseOffset, 9);
    });
    test('25000 -> 25.000', () {
      final out = _apply('2500', '25000');
      expect(out.text, '25.000');
    });
    test('typing in the middle keeps the cursor by the same digit', () {
      // "1.000" + type "5" after the first digit -> "15.000", cursor
      // after the "5" (offset 2).
      final out = _apply('1.000', '15.000', 2);
      expect(out.text, '15.000');
      expect(out.selection.baseOffset, 2);
    });
  });

  group('ThousandSeparatorInputFormatter — deleting', () {
    test('deleting a digit un-groups and re-groups', () {
      // "1.000" -> backspace last digit -> "100" stays "100".
      final out = _apply('1.000', '100', 3);
      expect(out.text, '100');
      expect(out.selection.baseOffset, 3);
    });
    test('deleting a separator keeps the value and a sane cursor', () {
      // "1.000", cursor after "1." (offset 2), delete "." -> "1000"
      // with cursor after "1" (offset 1) -> re-formats to "1.000".
      final out = _apply('1.000', '1000', 1);
      expect(out.text, '1.000');
      expect(out.selection.baseOffset, 1);
    });
    test('deleting everything leaves empty', () {
      final out = _apply('1', '', 0);
      expect(out.text, '');
    });
  });

  group('ThousandSeparatorInputFormatter — pasting', () {
    test('paste raw 1000000 -> 1.000.000', () {
      final out = _apply('', '1000000');
      expect(out.text, '1.000.000');
      expect(out.selection.baseOffset, 9);
    });
    test('paste already-formatted 1.000.000 stays 1.000.000', () {
      final out = _apply('', '1.000.000');
      expect(out.text, '1.000.000');
      expect(out.selection.baseOffset, 9);
    });
    test('paste with Rp prefix and spaces normalises', () {
      final out = _apply('', 'Rp 25.000');
      expect(out.text, '25.000');
    });
  });

  group('ThousandSeparatorInputFormatter — decimals & edge cases', () {
    test('decimal comma preserved: 1500,5 -> 1.500,5', () {
      final out = _apply('1500,', '1500,5');
      expect(out.text, '1.500,5');
      expect(out.selection.baseOffset, 7);
    });
    test('cursor just after the comma stays just after the comma', () {
      final out = _apply('1.500', '1.500,', 6);
      expect(out.text, '1.500,');
      expect(out.selection.baseOffset, 6);
    });
    test('typing a fraction digit keeps the cursor in the fraction', () {
      final out = _apply('1.500,', '1.500,5', 7);
      expect(out.text, '1.500,5');
      expect(out.selection.baseOffset, 7);
    });
    test('empty stays empty', () {
      final out = _apply('', '');
      expect(out.text, '');
    });
    test('leading zeros collapse: 0001000 -> 1.000', () {
      final out = _apply('000100', '0001000');
      expect(out.text, '1.000');
      expect(out.selection.baseOffset, 5);
    });
    test('lone zero stays zero', () {
      final out = _apply('', '0');
      expect(out.text, '0');
    });
    test('allowDecimal false drops the comma', () {
      const noDecimal = ThousandSeparatorInputFormatter(allowDecimal: false);
      final out = noDecimal.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(
          text: '1500,5',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(out.text, '1.500');
    });
  });

  group('widget: real amount field shows dots while typing', () {
    testWidgets('enterText 1000000 shows 1.000.000', (tester) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: const [ThousandSeparatorInputFormatter()],
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '1000000');
      await tester.pump();
      expect(ctrl.text, '1.000.000');
      // parseRupiah round-trips what the field shows.
      expect(parseRupiah(ctrl.text), 1000000);
    });

    testWidgets('enterText 1500,5 shows 1.500,5', (tester) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: const [ThousandSeparatorInputFormatter()],
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '1500,5');
      await tester.pump();
      expect(ctrl.text, '1.500,5');
    });
  });
}
