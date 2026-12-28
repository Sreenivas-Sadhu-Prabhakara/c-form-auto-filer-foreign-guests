import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/register.dart';
import 'package:cform_register/domain/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'register_test.dart' show completeDraft;

GuestView guestArrivingAt(String arrival, {bool filed = false}) {
  ForeignerRegister register;
  (register, _) = ForeignerRegister.empty().prepare(
    values: completeDraft(arrival: arrival),
    passportDataSource: PassportDataSource.mrzVerified,
    recordedAt: DateTime.utc(2026, 12, 14, 16),
  );
  if (filed) {
    (register, _) = register.confirmFiledOnPortal(
      guestId: 'G1',
      recordedAt: DateTime.utc(2026, 12, 14, 17),
      filingReference: 'ACK',
    );
  }
  return register.guests().single;
}

void main() {
  const OperatorSettings settings = OperatorSettings(
    establishmentName: 'Hill View Homestay',
    establishmentAddress: '12 Market Road',
    layoutCheckedVersion: formCLayoutVersion,
    reportingWindowChecked: true,
  );

  group('the window is the law\'s for Form III, and says so', () {
    test('the caveat states the rule and its 24 hours', () {
      expect(reportingWindowCaveat, contains('Rule 17'));
      expect(
        reportingWindowCaveat,
        contains('24 hours of the guest\'s arrival'),
      );
      expect(reportingWindowCaveat, contains('Overseas Citizen of India'));
    });

    test('every countdown line repeats whose figure it is', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 15, 6),
      );
      expect(status.headline, contains('24h limit for Form III (rule 17(5))'));
    });
  });

  group('time remaining', () {
    test('within the window', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 15, 2),
      );
      expect(status.state, WindowState.withinWindow);
      expect(status.remaining, const Duration(hours: 18));
      expect(status.dueAt, DateTime(2026, 12, 15, 20));
      expect(status.headline, contains('18h left'));
    });

    test('the last quarter of the window is called out', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 15, 15),
      );
      expect(status.state, WindowState.nearingEnd);
      expect(status.headline, startsWith('Only 5h left'));
    });

    test('exactly on the boundary is past, not within', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 15, 20),
      );
      expect(status.state, WindowState.pastWindow);
    });

    test('past the window counts up, and says how far', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 16, 2, 30),
      );
      expect(status.state, WindowState.pastWindow);
      expect(status.headline, contains('6h 30m past'));
    });

    test('minutes are spelled out under an hour', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings,
        DateTime(2026, 12, 15, 19, 20),
      );
      expect(status.headline, contains('40m'));
    });

    test('a different configured window moves the whole computation', () {
      final WindowStatus status = reportingStatus(
        guestArrivingAt('2026-12-14T20:00'),
        settings.copyWith(reportingWindowHours: 12),
        DateTime(2026, 12, 15, 10),
      );
      // The same arrival and the same clock: only the operator's figure moved.
      expect(status.state, WindowState.pastWindow);
      expect(status.headline, contains('2h past the 12h target you set'));
      expect(
        reportingStatus(
          guestArrivingAt('2026-12-14T20:00'),
          settings,
          DateTime(2026, 12, 15, 10),
        ).state,
        WindowState.withinWindow,
      );
    });
  });

  group('states that must not read as time in hand', () {
    test('no arrival recorded is a problem, not a clean slate', () {
      // A record whose arrival will not parse.
      final GuestView broken = GuestView(
        guestId: 'G1',
        preparedSeq: 0,
        effectiveSeq: 0,
        entryHash: 'x',
        preparedAt: DateTime.utc(2026, 12, 14, 16),
        values: const <String, String>{'arrived_at_property_at': 'last night'},
        passportDataSource: PassportDataSource.typedByOperator,
        correctionSeqs: const <int>[],
        filedAt: null,
        filingReference: '',
      );
      final WindowStatus status = reportingStatus(
        broken,
        settings,
        DateTime(2026, 12, 15),
      );
      expect(status.state, WindowState.arrivalNotRecorded);
      expect(status.remaining, isNull);
      expect(status.headline, contains('not the same as nothing being due'));
    });

    test(
      'a confirmed filing stops the countdown without claiming anything',
      () {
        final WindowStatus status = reportingStatus(
          guestArrivingAt('2026-12-14T20:00', filed: true),
          settings,
          DateTime(2026, 12, 20),
        );
        expect(status.state, WindowState.filingConfirmed);
        expect(
          status.headline,
          contains('You recorded this Form III as filed'),
        );
      },
    );
  });

  group(
    'exports stay shut until the operator confirms what was not sourced',
    () {
      test('a fresh install cannot export', () {
        const OperatorSettings fresh = OperatorSettings();
        expect(fresh.exportsAllowed, isFalse);
        expect(fresh.exportBlockReasons, hasLength(3));
      });

      test('each unchecked confirmation is named', () {
        const OperatorSettings half = OperatorSettings(
          establishmentName: 'Hill View',
          establishmentAddress: '12 Market Road',
          layoutCheckedVersion: formCLayoutVersion,
        );
        expect(half.exportsAllowed, isFalse);
        expect(half.exportBlockReasons.single, contains('reporting rules'));
      });

      test('with both ticked and an address, exporting opens', () {
        expect(settings.exportsAllowed, isTrue);
        expect(settings.exportBlockReasons, isEmpty);
      });
    },
  );

  group('settings round trip', () {
    test('through JSON', () {
      final OperatorSettings restored = OperatorSettings.fromJson(
        settings.copyWith(reportingWindowHours: 48).toJson(),
      );
      expect(restored.reportingWindowHours, 48);
      expect(restored.establishmentName, 'Hill View Homestay');
      expect(restored.layoutCheckedAgainstPortal, isTrue);
    });

    test('an empty document falls back to the starting figure', () {
      final OperatorSettings restored = OperatorSettings.fromJson(
        <String, Object?>{},
      );
      expect(restored.reportingWindowHours, defaultReportingWindowHours);
      expect(restored.layoutCheckedAgainstPortal, isFalse);
      expect(restored.exportsAllowed, isFalse);
    });
  });
}
