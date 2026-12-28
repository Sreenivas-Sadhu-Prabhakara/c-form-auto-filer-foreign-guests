import 'dart:io';

import 'package:cform_register/data/register_store.dart';
import 'package:cform_register/domain/export.dart';
import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/law.dart';
import 'package:cform_register/domain/register.dart';
import 'package:cform_register/domain/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'register_test.dart' show completeDraft;

const OperatorSettings checked = OperatorSettings(
  establishmentName: 'Hill View Homestay',
  establishmentAddress: '12 Market Road',
  layoutCheckedVersion: formCLayoutVersion,
  reportingWindowChecked: true,
);

ForeignerRegister oneGuest(String arrival) => ForeignerRegister.empty()
    .prepare(
      values: completeDraft(arrival: arrival),
      passportDataSource: PassportDataSource.mrzVerified,
      recordedAt: DateTime.utc(2026, 12, 14, 16),
    )
    .$1;

void main() {
  group('the arrival date decides the form', () {
    test('last minute of the old law is Form C, first of the new Form III', () {
      expect(regimeFor(DateTime(2025, 8, 31, 23, 59)).formName, 'Form C');
      expect(regimeFor(DateTime(2025, 9, 1)).formName, 'Form III');
      expect(regimeFor(null).formName, 'Form III');
      expect(form3.law, contains('Immigration and Foreigners Rules 2025'));
      expect(formC.law, contains('repealed on 1 September 2025'));
    });

    test(
      'Form III counts the law\'s 24 hours; Form C the operator\'s figure',
      () {
        final OperatorSettings longer = checked.copyWith(
          reportingWindowHours: 48,
        );
        final DateTime now = DateTime(2026, 12, 16, 0);
        final WindowStatus form3Stay = reportingStatus(
          oneGuest('2026-12-14T20:00').guests().single,
          longer,
          now,
        );
        expect(form3Stay.windowHours, arrivalReportHours);
        expect(form3Stay.state, WindowState.pastWindow);
        expect(form3Stay.headline, contains('24h limit for Form III'));
        final GuestView oldStay = oneGuest('2025-08-31T20:00').guests().single;
        final WindowStatus formCStay = reportingStatus(
          oldStay,
          longer,
          DateTime(2025, 9, 1, 21),
        );
        expect(formCStay.windowHours, 48);
        expect(formCStay.state, WindowState.withinWindow);
        expect(formCStay.headline, contains('window you set for Form C'));
      },
    );

    test('a shorter target of the operator\'s own is kept', () {
      final WindowStatus s = reportingStatus(
        oneGuest('2026-12-14T20:00').guests().single,
        checked.copyWith(reportingWindowHours: 12),
        DateTime(2026, 12, 15, 9),
      );
      expect(s.windowHours, 12);
      expect(s.headline, contains('target you set (the law allows 24h)'));
    });
  });

  group('departure', () {
    test('it is its own entry, and the chain still verifies', () {
      final (
        ForeignerRegister r,
        RegisterEntry e,
      ) = oneGuest('2026-12-14T20:00').recordDeparture(
        guestId: 'G1',
        departedAt: DateTime(2026, 12, 18, 10),
        recordedAt: DateTime.utc(2026, 12, 18, 5),
      );
      expect(e.kind, RegisterEntryKind.departed);
      expect(e.values, <String, String>{departedAtKey: '2026-12-18T10:00'});
      expect(r.verify().ok, isTrue);
      expect(r.guests().single.departedAt, DateTime(2026, 12, 18, 10));
      expect(ForeignerRegister.fromJson(r.toJson()).verify().ok, isTrue);
    });

    test('before arrival, in the future, or a silent second one: refused', () {
      final ForeignerRegister r = oneGuest('2026-12-14T20:00');
      expect(
        () => r.recordDeparture(
          guestId: 'G1',
          departedAt: DateTime(2026, 12, 14, 19),
          recordedAt: DateTime.utc(2026, 12, 18),
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
      expect(
        () => r.recordDeparture(
          guestId: 'G1',
          departedAt: DateTime(2026, 12, 20),
          recordedAt: DateTime.utc(2026, 12, 18),
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
      final ForeignerRegister left = r
          .recordDeparture(
            guestId: 'G1',
            departedAt: DateTime(2026, 12, 17, 9),
            recordedAt: DateTime.utc(2026, 12, 18),
          )
          .$1;
      expect(
        () => left.recordDeparture(
          guestId: 'G1',
          departedAt: DateTime(2026, 12, 17, 11),
          recordedAt: DateTime.utc(2026, 12, 18, 1),
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
      final (ForeignerRegister fixed, RegisterEntry again) = left
          .recordDeparture(
            guestId: 'G1',
            departedAt: DateTime(2026, 12, 17, 11),
            recordedAt: DateTime.utc(2026, 12, 18, 1),
            note: 'left at 11, not 9',
          );
      expect(again.supersedes, 1);
      expect(fixed.guests().single.departedAt, DateTime(2026, 12, 17, 11));
      expect(fixed.historyOf('G1'), hasLength(3));
    });

    test('reporting it needs a departure and the portal reference', () {
      final ForeignerRegister r = oneGuest('2026-12-14T20:00');
      expect(
        () => r.confirmDepartureReported(
          guestId: 'G1',
          recordedAt: DateTime.utc(2026, 12, 18),
          filingReference: 'ACK',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
      final ForeignerRegister left = r
          .recordDeparture(
            guestId: 'G1',
            departedAt: DateTime(2026, 12, 17, 9),
            recordedAt: DateTime.utc(2026, 12, 18),
          )
          .$1;
      expect(
        () => left.confirmDepartureReported(
          guestId: 'G1',
          recordedAt: DateTime.utc(2026, 12, 18, 1),
          filingReference: ' ',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
      final GuestView g = left
          .confirmDepartureReported(
            guestId: 'G1',
            recordedAt: DateTime.utc(2026, 12, 18, 1),
            filingReference: 'DEP-9',
          )
          .$1
          .guests()
          .single;
      expect(g.departureReported, isTrue);
      expect(g.departureReference, 'DEP-9');
      expect(
        departureStatus(g, DateTime(2026, 12, 30)).state,
        DepartureState.reported,
      );
    });

    GuestView leftAt(String arrival, DateTime departed) => oneGuest(arrival)
        .recordDeparture(
          guestId: 'G1',
          departedAt: departed,
          recordedAt: DateTime.utc(2027),
        )
        .$1
        .guests()
        .single;

    test('24 hours from departure; the boundary itself is past', () {
      final GuestView g = leftAt('2026-12-14T20:00', DateTime(2026, 12, 17, 9));
      final DepartureStatus early = departureStatus(
        g,
        DateTime(2026, 12, 17, 10),
      );
      expect(early.state, DepartureState.withinWindow);
      expect(early.dueAt, DateTime(2026, 12, 18, 9));
      expect(early.headline, contains('23h left of the 24h limit'));
      expect(
        departureStatus(g, DateTime(2026, 12, 18, 4)).state,
        DepartureState.nearingEnd,
      );
      expect(
        departureStatus(g, DateTime(2026, 12, 18, 9)).state,
        DepartureState.pastWindow,
      );
    });

    test('a departure before 1 September 2025 states no rule', () {
      expect(
        departureStatus(
          leftAt('2025-08-30T10:00', DateTime(2025, 8, 31, 23, 59)),
          DateTime(2026),
        ).state,
        DepartureState.beforeRule,
      );
      expect(
        departureStatus(
          leftAt('2025-08-30T10:00', DateTime(2025, 9, 1)),
          DateTime(2025, 9, 1, 1),
        ).state,
        DepartureState.withinWindow,
      );
    });

    test('no departure recorded says the report will be due', () {
      final DepartureStatus s = departureStatus(
        oneGuest('2026-12-14T20:00').guests().single,
        DateTime(2026, 12, 30),
      );
      expect(s.state, DepartureState.notRecorded);
      expect(s.needsAction, isFalse);
      expect(s.headline, contains('due within 24h'));
    });
  });

  group('a register saved by the published version', () {
    late RegisterStore store;
    setUp(() async {
      store = RegisterStore(
        MemoryRegisterFile(
          File('test/fixtures/published_register.json').readAsStringSync(),
        ),
      );
      await store.load();
    });

    test('opens, verifies, and keeps every value', () {
      expect(store.loadError, isNull);
      expect(store.register.verify().ok, isTrue);
      final List<GuestView> guests = store.register.guests();
      expect(guests.map((GuestView g) => g.displayName), <String>[
        'NOVÁK, ANNA MARIA',
        'ERIKSSON, ANNA MARIA',
      ]);
      expect(guests.last.filingReference, 'ACK-1');
    });

    test('an entry made under the old rule keeps the old form', () {
      final List<GuestView> guests = store.register.guests();
      final DateTime now = DateTime(2025, 9, 1, 3);
      expect(reportingStatus(guests.last, store.settings, now).regime, formC);
      expect(reportingStatus(guests.first, store.settings, now).regime, form3);
    });

    test('saved figures the law moved past are named, not changed', () async {
      expect(store.settings.reportingWindowHours, 48);
      expect(store.settings.outdated, hasLength(2));
      expect(store.settings.outdated.first, contains('48 hours'));
      expect(store.settings.outdated.last, contains('working-layout-v1'));
      expect(store.settings.exportsAllowed, isFalse);
      await store.takeLegalWindow();
      expect(store.settings.reportingWindowHours, arrivalReportHours);
      expect(store.settings.outdated, hasLength(1));
    });

    test('new departure entries chain onto the old ones', () async {
      await store.recordDeparture(
        guestId: 'G2',
        departedAt: DateTime(2025, 9, 3, 10),
      );
      expect(store.register.entries, hasLength(5));
      expect(store.register.verify().ok, isTrue);
    });
  });

  group('exports name the form of each stay', () {
    test('sheet title, law line and file name', () {
      final DateTime now = DateTime(2026, 12, 15, 10, 30);
      final GuestView newStay = oneGuest('2026-12-14T20:00').guests().single;
      final String sheet = formCDraftSheet(
        guest: newStay,
        settings: checked,
        chain: const ChainCheck.intact(1),
        now: now,
      );
      expect(sheet, startsWith('FORM III DATA'));
      expect(sheet, contains('Immigration and Foreigners Rules 2025'));
      expect(sheet, contains('Departure              : not recorded'));
      final GuestView oldStay = oneGuest('2025-08-20T10:00').guests().single;
      expect(
        formCDraftSheet(
          guest: oldStay,
          settings: checked,
          chain: const ChainCheck.intact(1),
          now: now,
        ),
        startsWith('FORM C DATA'),
      );
      expect(
        exportFileName(kind: 'sheet', now: now, guestId: 'G1', regime: form3),
        'form-iii-sheet-G1-2026-12-15-1030',
      );
      expect(
        exportFileName(kind: 'sheet', now: now, guestId: 'G1', regime: formC),
        'form-c-sheet-G1-2026-12-15-1030',
      );
    });

    test('the CSV carries the form and the departure', () {
      final GuestView g = oneGuest('2026-12-14T20:00')
          .recordDeparture(
            guestId: 'G1',
            departedAt: DateTime(2026, 12, 17, 9),
            recordedAt: DateTime.utc(2026, 12, 18),
          )
          .$1
          .guests()
          .single;
      final String csv = registerCsv(
        guests: <GuestView>[g],
        settings: checked,
        chain: const ChainCheck.intact(2),
        now: DateTime(2026, 12, 17, 12),
      );
      expect(csv, contains('register_id,form,prepared_at_utc'));
      expect(csv, contains('departed_at,departure_reported_at_utc'));
      expect(csv, contains('G1,Form III,'));
      expect(csv, contains('2026-12-17T09:00'));
    });
  });

  test('retention and OCI are stated as the rule', () {
    expect(retentionRule, contains('at least one year'));
    expect(retentionRule, contains('signature'));
    expect(whoIsCovered, contains('Overseas Citizen of India'));
    expect(reportingWindowCaveat, contains('24 hours'));
    expect(notSubmittedWarning, contains('Form III'));
  });
}
