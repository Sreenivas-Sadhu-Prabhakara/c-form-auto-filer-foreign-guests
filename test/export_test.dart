import 'package:cform_register/domain/export.dart';
import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/law.dart';
import 'package:cform_register/domain/register.dart';
import 'package:cform_register/domain/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'register_test.dart' show completeDraft;

const OperatorSettings ready = OperatorSettings(
  establishmentName: 'Hill View Homestay',
  establishmentAddress: '12 Market Road, Madikeri',
  layoutCheckedVersion: formCLayoutVersion,
  reportingWindowChecked: true,
);

ForeignerRegister registerWithOneGuest({bool filed = false}) {
  ForeignerRegister register;
  (register, _) = ForeignerRegister.empty().prepare(
    values: completeDraft(),
    passportDataSource: PassportDataSource.mrzVerified,
    recordedAt: DateTime.utc(2026, 12, 14, 16),
  );
  if (filed) {
    (register, _) = register.confirmFiledOnPortal(
      guestId: 'G1',
      recordedAt: DateTime.utc(2026, 12, 14, 18),
      filingReference: 'FRRO-ACK-123',
    );
  }
  return register;
}

final DateTime now = DateTime(2026, 12, 15, 10, 30);

void main() {
  group('file names carry no identifier', () {
    test('neither a passport number nor a name reaches the file name', () {
      final String sheet = exportFileName(
        kind: 'sheet',
        now: now,
        guestId: 'G1',
        regime: form3,
      );
      expect(sheet, 'form-iii-sheet-G1-2026-12-15-1030');
      expect(sheet, isNot(contains('L898902C3')));
      expect(sheet, isNot(contains('ERIKSSON')));
    });

    test('the register export is named by the clock alone', () {
      expect(
        exportFileName(kind: 'register', now: now),
        'foreign-guest-register-2026-12-15-1030',
      );
    });
  });

  group('the stamp on every export', () {
    test('a ready install stamps PREPARED, never filed', () {
      expect(exportStamp(ready), 'PREPARED - NOT SUBMITTED');
      expect(exportStamp(ready), isNot(contains('FILED')));
    });

    test('an unchecked install stamps DRAFT', () {
      expect(exportStamp(const OperatorSettings()), 'DRAFT - UNCHECKED');
    });
  });

  group('the report sheet', () {
    late String sheet;

    setUp(() {
      final ForeignerRegister register = registerWithOneGuest();
      sheet = formCDraftSheet(
        guest: register.guests().single,
        settings: ready,
        chain: register.verify(),
        now: now,
      );
    });

    test('it opens with all three standing statements', () {
      expect(sheet, startsWith('FORM III DATA - PREPARED - NOT SUBMITTED'));
      expect(sheet, contains(notSubmittedWarning));
      expect(sheet, contains(layoutWarning));
      expect(sheet, contains(reportingWindowCaveat));
    });

    test('it never says the form was filed when it was not', () {
      expect(sheet, contains('NOT confirmed by the operator'));
      expect(
        sheet,
        contains('File it yourself on the Bureau of Immigration portal'),
      );
    });

    test('it says where the passport fields came from', () {
      expect(sheet, contains('every ICAO 9303 check digit matched'));
    });

    test('it carries the chain check and the register ids', () {
      expect(sheet, contains('Chain intact'));
      expect(sheet, contains('Register id            : G1'));
      expect(sheet, contains('Entry in force         : 0'));
    });

    test('every field of the layout appears, blanks marked as blank', () {
      for (final FormCField field in formCFields) {
        expect(sheet, contains('${field.label}:'), reason: field.key);
      }
      expect(sheet, contains('(blank)'));
      expect(sheet, contains('L898902C3'));
    });

    test('a confirmed filing is reported as the operator\'s statement', () {
      final ForeignerRegister register = registerWithOneGuest(filed: true);
      final String filedSheet = formCDraftSheet(
        guest: register.guests().single,
        settings: ready,
        chain: register.verify(),
        now: now,
      );
      expect(filedSheet, contains('operator confirmed at'));
      expect(filedSheet, contains('FRRO-ACK-123'));
      // Even then, the sheet itself is still only prepared.
      expect(
        filedSheet,
        startsWith('FORM III DATA - PREPARED - NOT SUBMITTED'),
      );
    });
  });

  group('the register CSV', () {
    late String csv;
    late List<String> rows;

    setUp(() {
      final ForeignerRegister register = registerWithOneGuest();
      csv = registerCsv(
        guests: register.guests(),
        settings: ready,
        chain: register.verify(),
        now: now,
      );
      rows = csv.split('\n');
    });

    test('the warnings survive into the spreadsheet', () {
      expect(csv, contains('FOREIGN GUEST REPORT DATA'));
      expect(csv, contains('PREPARED - NOT SUBMITTED'));
      expect(csv, contains('does not submit anything'));
      expect(csv, contains('working layout'));
      expect(csv, contains('Arrival report: 24 hours for Form III stays'));
    });

    test('the header names every layout field', () {
      final String header = rows.firstWhere(
        (String r) => r.startsWith('register_id'),
      );
      for (final FormCField field in formCFields) {
        expect(header, contains(field.key), reason: field.key);
      }
      expect(header, contains('passport_fields_from'));
      expect(header, contains('filing_confirmed_at_utc'));
    });

    test('the guest row carries the full values and the entry hash', () {
      final String row = rows.firstWhere((String r) => r.startsWith('G1,'));
      expect(row, contains('L898902C3'));
      expect(row, contains('mrz_verified'));
      expect(row, contains('24h limit for Form III'));
    });

    test('a value with a comma or a quote is quoted properly', () {
      ForeignerRegister register;
      (register, _) = ForeignerRegister.empty().prepare(
        values: <String, String>{
          ...completeDraft(),
          'remarks': 'Room 4, "quiet side", half-board',
        },
        passportDataSource: PassportDataSource.typedByOperator,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      final String out = registerCsv(
        guests: register.guests(),
        settings: ready,
        chain: register.verify(),
        now: now,
      );
      expect(out, contains('"Room 4, ""quiet side"", half-board"'));
    });

    test('an empty register says so instead of reading as all clear', () {
      final String empty = registerCsv(
        guests: const <GuestView>[],
        settings: ready,
        chain: ForeignerRegister.empty().verify(),
        now: now,
      );
      expect(empty, contains('The register holds no guests'));
      expect(empty, contains('not that nothing is due'));
    });

    test('a broken chain is reported in the export itself', () {
      final ForeignerRegister register = registerWithOneGuest();
      final List<Map<String, Object?>> raw = register.toJson();
      raw[0]['hash'] = 'tampered';
      final ForeignerRegister reloaded = ForeignerRegister.fromJson(raw);
      final String out = registerCsv(
        guests: reloaded.guests(),
        settings: ready,
        chain: reloaded.verify(),
        now: now,
      );
      expect(out, contains('Chain breaks at entry 0'));
    });
  });
}
