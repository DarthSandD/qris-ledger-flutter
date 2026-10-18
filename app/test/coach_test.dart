library;

/// Per-feature onboarding coach tests (v2.2.0):
/// * all 8 coaches exist with what/why/how copy + required lines,
///   Bahasa Indonesia, kind tone (no banned English, no shaming words).
/// * flags: shown once (isSeen false → markSeen → true), reset clears,
///   Hive mirror is written fire-and-forget.
/// * Hive hang cannot block markSeen (a never-completing Hive write
///   must not stall the caller).
/// * presenter queue: coaches show one at a time, never stacked.
/// * CoachTrigger auto-shows on first visible layout, then never again.
/// * Panduan replay force-shows even when the coach was already seen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/coach.dart';
import 'package:qris_ledger/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Exact English labels that must never appear in user-facing coach copy
/// (same ban list as saku_copy_test.dart).
const _bannedEnglish = [
  'Ledger',
  'Insights',
  'Salary',
  'Strict Mode',
  'Handoff',
  'Settings',
];

/// Shaming words that must never appear in coach copy.
const _shamingWords = [
  'boros',
  'malas',
  'gagal',
  'bodoh',
  'ceroboh',
  'menyalahkan',
  'dihukum',
];

Future<void> _pumpFor(WidgetTester tester, Duration total) async {
  var remaining = total;
  while (remaining > Duration.zero) {
    final step = remaining > const Duration(milliseconds: 200)
        ? const Duration(milliseconds: 200)
        : remaining;
    await tester.pump(step);
    remaining -= step;
  }
}

/// Lets fire-and-forget Hive mirrors land (they complete in microtasks).
Future<void> _flushMirrors() async {
  await Future<void>.delayed(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, bool> hiveMirror;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    hiveMirror = {};
    CoachFlags.instance = CoachFlags(
      hiveRead: (key) => hiveMirror[key],
      hiveWrite: (key, value) async {
        hiveMirror[key] = value;
      },
      hiveDelete: (key) async {
        hiveMirror.remove(key);
      },
    );
    CoachPresenter.debugResetQueue();
  });

  tearDown(() {
    CoachPresenter.debugResetQueue();
    CoachFlags.instance = CoachFlags();
  });

  test('all 8 coaches exist with what/why/how copy', () {
    expect(coachContents.length, CoachFeature.values.length);
    for (final feature in CoachFeature.values) {
      final content = coachContents[feature]!;
      expect(content.title, isNotEmpty);
      expect(content.what, isNotEmpty);
      expect(content.why, isNotEmpty);
      expect(content.how, isNotEmpty);
    }
  });

  test('coach copy carries the required lines', () {
    expect(
      coachContents[CoachFeature.scan]!.tagline,
      'Scan untuk tahu. Scan untuk lindungi.',
    );
    expect(
      coachContents[CoachFeature.scan]!.why,
      contains('Saku tidak membayar, kamu yang bayar di dompetmu'),
    );
    expect(
      coachContents[CoachFeature.riwayat]!.why,
      contains('hapus kapan saja'),
    );
    expect(
      coachContents[CoachFeature.ringkasan]!.why,
      contains('tanpa penilaian'),
    );
    expect(
      coachContents[CoachFeature.gaji]!.why,
      contains('ubah kapan saja'),
    );
    expect(
      coachContents[CoachFeature.strict]!.why,
      contains('kamu yang buka dengan kesadaran'),
    );
    expect(
      coachContents[CoachFeature.handoff]!.why,
      contains('Saku tidak pernah kirim sendiri'),
    );
    expect(
      coachContents[CoachFeature.pin]!.why,
      contains('hanya di HP-mu'),
    );
    expect(
      coachContents[CoachFeature.export]!.why,
      contains('Datamu, file-mu'),
    );
  });

  test('coach copy has no banned English and no shaming words', () {
    for (final feature in CoachFeature.values) {
      final content = coachContents[feature]!;
      final all =
          '${content.title} ${content.what} ${content.why} ${content.how} ${content.tagline ?? ''}';
      for (final banned in _bannedEnglish) {
        expect(
          all.contains(banned),
          isFalse,
          reason: '$feature coach must not contain "$banned"',
        );
      }
      final lower = all.toLowerCase();
      for (final word in _shamingWords) {
        expect(
          lower.contains(word),
          isFalse,
          reason: '$feature coach must not contain "$word"',
        );
      }
    }
  });

  test('flags: shown once, reset clears, Hive mirror written', () async {
    final flags = CoachFlags.instance;
    expect(await flags.isSeen(CoachFeature.scan), isFalse);
    await flags.markSeen(CoachFeature.scan);
    expect(await flags.isSeen(CoachFeature.scan), isTrue);
    await _flushMirrors();
    expect(hiveMirror['coachSeen_scan'], isTrue);
    await flags.reset(CoachFeature.scan);
    await _flushMirrors();
    expect(await flags.isSeen(CoachFeature.scan), isFalse);
    expect(hiveMirror.containsKey('coachSeen_scan'), isFalse);
  });

  test('flags: resetAll clears every coach', () async {
    final flags = CoachFlags.instance;
    await flags.markSeen(CoachFeature.scan);
    await flags.markSeen(CoachFeature.pin);
    expect(await flags.isSeen(CoachFeature.scan), isTrue);
    expect(await flags.isSeen(CoachFeature.pin), isTrue);
    await flags.resetAll();
    await _flushMirrors();
    expect(await flags.isSeen(CoachFeature.scan), isFalse);
    expect(await flags.isSeen(CoachFeature.pin), isFalse);
  });

  test('Hive hang cannot block markSeen', () async {
    final hanging = CoachFlags(
      hiveRead: (_) => null,
      hiveWrite: (_, __) => Completer<void>().future,
      hiveDelete: (_) async {},
    );
    // A never-completing Hive write must not stall the caller.
    await hanging
        .markSeen(CoachFeature.scan)
        .timeout(const Duration(seconds: 5));
    expect(await hanging.isSeen(CoachFeature.scan), isTrue);
  });

  testWidgets('already-seen coach does not show', (tester) async {
    await CoachFlags.instance.markSeen(CoachFeature.scan);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    final ctx = tester.element(find.byType(Scaffold));
    final shown = maybeShowCoach(ctx, CoachFeature.scan);
    await tester.pump();
    expect(find.text('Mengerti'), findsNothing);
    expect(await shown, isFalse);
  });

  testWidgets('queue: coaches show one at a time, never stacked',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    final ctx = tester.element(find.byType(Scaffold));
    final first = maybeShowCoach(ctx, CoachFeature.scan);
    final second = maybeShowCoach(ctx, CoachFeature.riwayat);
    await _pumpFor(tester, const Duration(milliseconds: 400));
    // First coach visible, second not yet (never stacked).
    expect(find.text('Scan QRIS'), findsOneWidget);
    expect(find.text('Riwayat'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('coach-mengerti')));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    // Second coach appears only after the first is dismissed.
    expect(find.text('Riwayat'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('coach-lewati')));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(
      await CoachFlags.instance.isSeen(CoachFeature.scan),
      isTrue,
    );
    expect(
      await CoachFlags.instance.isSeen(CoachFeature.riwayat),
      isTrue,
    );
  });

  testWidgets('CoachTrigger auto-shows once on first visible layout',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: const Scaffold(
          body: CoachTrigger(
            feature: CoachFeature.scan,
            child: Text('Isi'),
          ),
        ),
      ),
    );
    // Settle delay has not elapsed yet — no sheet.
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Mengerti'), findsNothing);
    // Past the settle delay — sheet appears.
    await _pumpFor(tester, const Duration(milliseconds: 1200));
    expect(find.text('Scan QRIS'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('coach-lewati')));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(
      await CoachFlags.instance.isSeen(CoachFeature.scan),
      isTrue,
    );
    // Never auto-shows again.
    await _pumpFor(tester, const Duration(milliseconds: 1500));
    expect(find.text('Mengerti'), findsNothing);
  });

  testWidgets('Panduan replay force-shows an already-seen coach',
      (tester) async {
    await CoachFlags.instance.markSeen(CoachFeature.scan);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: const Scaffold(
          body: SingleChildScrollView(child: CoachGuideSection()),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Scan QRIS'));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.text('Mengerti'), findsOneWidget);
    expect(find.text('Scan untuk tahu. Scan untuk lindungi.'),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('coach-mengerti')));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.text('Mengerti'), findsNothing);
  });
}
