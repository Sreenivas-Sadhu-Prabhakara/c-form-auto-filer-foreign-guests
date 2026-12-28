import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/mrz.dart';
import 'package:flutter_test/flutter_test.dart';

import 'register_test.dart' show completeDraft;

void main() {
  group('the working layout', () {
    test('every field key is unique and every field has a label', () {
      expect(formCFieldsByKey.length, formCFields.length);
      for (final FormCField f in formCFields) {
        expect(f.label.trim(), isNotEmpty, reason: f.key);
      }
    });

    test('it says in its own text that it is not the prescribed form', () {
      expect(layoutWarning, contains(formCLayoutVersion));
      expect(layoutWarning, contains('own working layout'));
      expect(layoutWarning, contains('Form III'));
      expect(layoutWarning, contains('before you file'));
    });

    test('the standing notice says nothing is submitted', () {
      expect(notSubmittedWarning, contains('does not submit anything'));
      expect(notSubmittedWarning, contains('no network calls'));
      expect(notSubmittedWarning, contains('yourself'));
    });

    test('the passport and visa numbers are the masked fields', () {
      final Iterable<String> sensitive = formCFields
          .where((FormCField f) => f.sensitive)
          .map((FormCField f) => f.key);
      expect(
        sensitive,
        containsAll(<String>['passport_number', 'visa_number']),
      );
    });
  });

  group('validation', () {
    test('a complete draft has no problems', () {
      expect(validateFormCValues(completeDraft()), isEmpty);
    });

    test('a missing required field is named, with its label', () {
      final List<FormCProblem> problems = validateFormCValues(<String, String>{
        ...completeDraft(),
        'nationality_name': '',
      });
      expect(problems, hasLength(1));
      expect(problems.single.fieldKey, 'nationality_name');
      expect(problems.single.label, contains('Nationality'));
    });

    test('a key outside the layout is reported, not ignored', () {
      final List<FormCProblem> problems = validateFormCValues(<String, String>{
        ...completeDraft(),
        'passport_scan': 'base64...',
      });
      expect(problems.single.message, contains('Not a field of'));
    });

    test('a choice field only takes one of its own values', () {
      // The trap this guards: a dropdown that submits its own label text.
      for (final String bad in <String>[
        'Male (M)',
        'male',
        '- not stated -',
        'f',
      ]) {
        final List<FormCProblem> problems = validateFormCValues(
          <String, String>{...completeDraft(), 'sex': bad},
        );
        expect(
          problems.map((FormCProblem p) => p.fieldKey),
          contains('sex'),
          reason: 'for "$bad"',
        );
      }
      for (final String good in <String>['M', 'F', 'X']) {
        expect(
          validateFormCValues(<String, String>{
            ...completeDraft(),
            'sex': good,
          }),
          isEmpty,
        );
      }
    });

    test('dates must be real dates in yyyy-MM-dd', () {
      for (final String bad in <String>[
        '12/08/1974',
        '1974-13-01',
        '1974-02-31',
        '74-08-12',
        'yesterday',
      ]) {
        expect(
          validateFormCValues(<String, String>{
            ...completeDraft(),
            'date_of_birth': bad,
          }).map((FormCProblem p) => p.fieldKey),
          contains('date_of_birth'),
          reason: 'for "$bad"',
        );
      }
    });

    test('the arrival needs a time as well as a date', () {
      expect(
        validateFormCValues(
          completeDraft(arrival: '2026-12-14'),
        ).map((FormCProblem p) => p.fieldKey),
        contains('arrived_at_property_at'),
      );
      expect(
        validateFormCValues(
          completeDraft(arrival: '2026-12-14T25:00'),
        ).map((FormCProblem p) => p.fieldKey),
        contains('arrived_at_property_at'),
      );
    });

    test('optional fields may be blank', () {
      expect(
        validateFormCValues(<String, String>{
          ...completeDraft(),
          'visa_number': '',
          'remarks': '',
        }),
        isEmpty,
      );
    });
  });

  group('mapping a verified MRZ onto the layout', () {
    test('it fills only the fields the zone carries', () {
      final MrzRead read = readPassportMrz(
        '${'P<UTOERIKSSON<<ANNA<MARIA'.padRight(44, '<')}\n'
        'L898902C36UTO7408122F1204159ZE184226B<<<<<10',
        now: DateTime(2026, 12, 15),
      );
      final FormCValues values = formCValuesFromMrz((read as MrzReadOk).fields);

      expect(values['surname'], 'ERIKSSON');
      expect(values['given_names'], 'ANNA MARIA');
      expect(values['sex'], 'F');
      expect(values['date_of_birth'], '1974-08-12');
      expect(values['nationality_code'], 'UTO');
      expect(values['passport_number'], 'L898902C3');
      expect(values['passport_valid_until'], '2012-04-15');

      // The zone carries none of these, so the tool must not guess them.
      expect(values.containsKey('nationality_name'), isFalse);
      expect(values.containsKey('visa_number'), isFalse);
      expect(values.containsKey('passport_place_of_issue'), isFalse);
      expect(values.containsKey('arrival_in_india_date'), isFalse);
    });

    test('every key it produces is a key of the layout', () {
      final MrzRead read = readPassportMrz(
        '${'P<UTOERIKSSON<<ANNA<MARIA'.padRight(44, '<')}\n'
        'L898902C36UTO7408122F1204159ZE184226B<<<<<10',
        now: DateTime(2026, 12, 15),
      );
      for (final String key in formCValuesFromMrz(
        (read as MrzReadOk).fields,
      ).keys) {
        expect(formCFieldsByKey.containsKey(key), isTrue, reason: key);
      }
    });

    test('the sex it produces is one the layout accepts', () {
      for (final String zone in <String>['M', 'F', '<']) {
        final MrzRead read = readPassportMrz(
          '${'P<DEUMUSTERMANN<<ERIKA'.padRight(44, '<')}\n'
          '${_line2(sex: zone)}',
          now: DateTime(2026, 12, 15),
        );
        final FormCValues values = formCValuesFromMrz(
          (read as MrzReadOk).fields,
        );
        expect(
          formCFieldsByKey['sex']!.choices!.containsKey(values['sex']),
          isTrue,
        );
      }
    });
  });

  group('masking', () {
    test('all but the last three characters are hidden', () {
      expect(maskIdentifier('L898902C3'), '******2C3');
      expect(maskIdentifier('AB'), '**');
      expect(maskIdentifier(''), '');
      expect(maskIdentifier('   '), '');
    });

    test('a masked value shares no more than its last three characters', () {
      const String number = 'X1234567K';
      final String masked = maskIdentifier(number);
      expect(masked, isNot(number));
      expect(masked.length, number.length);
      expect(masked.replaceAll('*', '').length, 3);
    });

    test('only sensitive fields are masked', () {
      final FormCValues masked = maskSensitive(completeDraft());
      expect(masked['passport_number'], '******2C3');
      expect(masked['surname'], 'ERIKSSON');
      expect(masked['establishment_name'], 'Hill View Homestay');
    });
  });

  group('date helpers', () {
    test('round trip', () {
      expect(formatIsoDate(DateTime(1974, 8, 2)), '1974-08-02');
      expect(parseIsoDate('1974-08-02'), DateTime(1974, 8, 2));
      expect(
        formatLocalDateTime(DateTime(2026, 12, 14, 9, 5)),
        '2026-12-14T09:05',
      );
      expect(
        parseLocalDateTime('2026-12-14T09:05'),
        DateTime(2026, 12, 14, 9, 5),
      );
    });

    test('a malformed arrival reads as absent, not as the epoch', () {
      expect(assertedArrival(<String, String>{}), isNull);
      expect(
        assertedArrival(<String, String>{'arrived_at_property_at': 'now'}),
        isNull,
      );
    });
  });
}

String _line2({String sex = 'M'}) {
  const String documentNumber = 'X123456Y<';
  const String birth = '900101';
  const String expiry = '350101';
  const String optional = '<<<<<<<<<<<<<<';
  final String head =
      '$documentNumber${mrzCheckDigit(documentNumber)!}DEU'
      '$birth${mrzCheckDigit(birth)!}$sex'
      '$expiry${mrzCheckDigit(expiry)!}'
      '$optional${mrzCheckDigit(optional)!}';
  final String composite =
      '${head.substring(0, 10)}${head.substring(13, 20)}'
      '${head.substring(21, 43)}';
  return '$head${mrzCheckDigit(composite)!}';
}
