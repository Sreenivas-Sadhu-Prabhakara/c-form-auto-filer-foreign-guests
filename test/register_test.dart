import 'dart:convert';

import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';

FormCValues completeDraft({
  String surname = 'ERIKSSON',
  String passport = 'L898902C3',
  String arrival = '2026-12-14T21:30',
}) => <String, String>{
  'establishment_name': 'Hill View Homestay',
  'establishment_address': '12 Market Road, Madikeri',
  'surname': surname,
  'given_names': 'ANNA MARIA',
  'sex': 'F',
  'date_of_birth': '1974-08-12',
  'nationality_code': 'UTO',
  'nationality_name': 'Utopian',
  'passport_number': passport,
  'passport_valid_until': '2031-04-15',
  'arrived_at_property_at': arrival,
};

void main() {
  group('appending', () {
    test('a prepared entry starts the chain and derives one guest', () {
      final (
        ForeignerRegister register,
        RegisterEntry entry,
      ) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );

      expect(entry.seq, 0);
      expect(entry.prevHash, '');
      expect(entry.version, registerEntryVersion);
      expect(entry.hash, isNotEmpty);
      expect(register.verify().ok, isTrue);

      final List<GuestView> guests = register.guests();
      expect(guests, hasLength(1));
      expect(guests.single.guestId, 'G1');
      expect(guests.single.displayName, 'ERIKSSON, ANNA MARIA');
      expect(guests.single.filingConfirmed, isFalse);
      expect(guests.single.corrected, isFalse);
    });

    test('an incomplete draft never reaches the chain', () {
      expect(
        () => ForeignerRegister.empty().prepare(
          values: <String, String>{'surname': 'SINGH'},
          passportDataSource: PassportDataSource.typedByOperator,
          recordedAt: DateTime.utc(2026),
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });

    test('a draft with a field outside the layout is refused', () {
      expect(
        () => ForeignerRegister.empty().prepare(
          values: <String, String>{...completeDraft(), 'nickname': 'Annie'},
          passportDataSource: PassportDataSource.typedByOperator,
          recordedAt: DateTime.utc(2026),
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });

    test('guest ids keep counting up', () {
      ForeignerRegister register = ForeignerRegister.empty();
      for (int i = 0; i < 3; i++) {
        (register, _) = register.prepare(
          values: completeDraft(surname: 'GUEST$i'),
          passportDataSource: PassportDataSource.typedByOperator,
          recordedAt: DateTime.utc(2026, 12, 14, 16, i),
        );
      }
      expect(
        register.guests().map((GuestView g) => g.guestId),
        // Newest first.
        <String>['G3', 'G2', 'G1'],
      );
    });

    test('the register refuses a back-dated entry', () {
      final (ForeignerRegister register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.typedByOperator,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      expect(
        () => register.prepare(
          values: completeDraft(surname: 'YESTERDAY'),
          passportDataSource: PassportDataSource.typedByOperator,
          recordedAt: DateTime.utc(2026, 12, 13),
        ),
        throwsA(
          isA<RegisterRuleViolation>().having(
            (RegisterRuleViolation e) => e.message,
            'message',
            contains('back-dated'),
          ),
        ),
      );
    });

    test('the recording time and the asserted arrival are separate', () {
      final (
        ForeignerRegister register,
        RegisterEntry entry,
      ) = ForeignerRegister.empty().prepare(
        values: completeDraft(arrival: '2026-12-10T08:15'),
        passportDataSource: PassportDataSource.typedByOperator,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      expect(entry.recordedAt, DateTime.utc(2026, 12, 14, 16));
      expect(
        assertedArrival(register.guests().single.values),
        DateTime(2026, 12, 10, 8, 15),
      );
    });
  });

  group('corrections', () {
    late ForeignerRegister register;

    setUp(() {
      (register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(surname: 'ERIKSON'),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
    });

    test('a correction is a new entry; the original stays', () {
      final (ForeignerRegister next, RegisterEntry correction) = register
          .correct(
            supersedesSeq: 0,
            values: completeDraft(surname: 'ERIKSSON'),
            passportDataSource: PassportDataSource.mrzVerified,
            recordedAt: DateTime.utc(2026, 12, 14, 17),
            note: 'Surname mis-typed at check-in.',
          );

      expect(next.entries, hasLength(2));
      expect(next.entries.first.values['surname'], 'ERIKSON');
      expect(correction.supersedes, 0);
      expect(correction.kind, RegisterEntryKind.correction);
      expect(next.verify().ok, isTrue);

      final GuestView guest = next.guests().single;
      expect(guest.values['surname'], 'ERIKSSON');
      expect(guest.effectiveSeq, 1);
      expect(guest.preparedSeq, 0);
      expect(guest.correctionSeqs, <int>[1]);
      expect(next.historyOf('G1'), hasLength(2));
    });

    test('a correction must say why', () {
      expect(
        () => register.correct(
          supersedesSeq: 0,
          values: completeDraft(),
          passportDataSource: PassportDataSource.mrzVerified,
          recordedAt: DateTime.utc(2026, 12, 14, 17),
          note: '   ',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });

    test('nothing outside the register can be superseded', () {
      expect(
        () => register.correct(
          supersedesSeq: 7,
          values: completeDraft(),
          passportDataSource: PassportDataSource.mrzVerified,
          recordedAt: DateTime.utc(2026, 12, 14, 17),
          note: 'why',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });
  });

  group('filing is the operator\'s statement, never the app\'s', () {
    late ForeignerRegister register;

    setUp(() {
      (register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
    });

    test('a prepared guest is not filed', () {
      expect(register.guests().single.filingConfirmed, isFalse);
      expect(register.guests().single.filedAt, isNull);
    });

    test('confirming filing needs a reference from the portal', () {
      expect(
        () => register.confirmFiledOnPortal(
          guestId: 'G1',
          recordedAt: DateTime.utc(2026, 12, 14, 18),
          filingReference: '  ',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });

    test('a confirmation is its own entry and does not touch the draft', () {
      final (ForeignerRegister next, RegisterEntry entry) = register
          .confirmFiledOnPortal(
            guestId: 'G1',
            recordedAt: DateTime.utc(2026, 12, 14, 18),
            filingReference: 'FRRO-ACK-123',
          );
      expect(entry.kind, RegisterEntryKind.filingConfirmedByOperator);
      expect(entry.values, isEmpty);
      final GuestView guest = next.guests().single;
      expect(guest.filingConfirmed, isTrue);
      expect(guest.filedAt, DateTime.utc(2026, 12, 14, 18));
      expect(guest.filingReference, 'FRRO-ACK-123');
      expect(guest.values['surname'], 'ERIKSSON');
      expect(next.verify().ok, isTrue);
    });

    test('a second confirmation does not move the first one', () {
      ForeignerRegister next;
      (next, _) = register.confirmFiledOnPortal(
        guestId: 'G1',
        recordedAt: DateTime.utc(2026, 12, 14, 18),
        filingReference: 'FIRST',
      );
      (next, _) = next.confirmFiledOnPortal(
        guestId: 'G1',
        recordedAt: DateTime.utc(2026, 12, 15, 9),
        filingReference: 'SECOND',
      );
      expect(next.guests().single.filedAt, DateTime.utc(2026, 12, 14, 18));
      expect(next.guests().single.filingReference, 'FIRST');
    });

    test('an unknown guest cannot be confirmed', () {
      expect(
        () => register.confirmFiledOnPortal(
          guestId: 'G9',
          recordedAt: DateTime.utc(2026, 12, 14, 18),
          filingReference: 'X',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });

    test('a filing confirmation cannot itself be corrected', () {
      final (ForeignerRegister next, _) = register.confirmFiledOnPortal(
        guestId: 'G1',
        recordedAt: DateTime.utc(2026, 12, 14, 18),
        filingReference: 'FRRO-ACK-123',
      );
      expect(
        () => next.correct(
          supersedesSeq: 1,
          values: completeDraft(),
          passportDataSource: PassportDataSource.mrzVerified,
          recordedAt: DateTime.utc(2026, 12, 14, 19),
          note: 'oops',
        ),
        throwsA(isA<RegisterRuleViolation>()),
      );
    });
  });

  group('the hash chain', () {
    ForeignerRegister threeEntries() {
      ForeignerRegister register;
      (register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      (register, _) = register.correct(
        supersedesSeq: 0,
        values: completeDraft(surname: 'ERIKSSON<FIXED'),
        passportDataSource: PassportDataSource.typedByOperator,
        recordedAt: DateTime.utc(2026, 12, 14, 17),
        note: 'fixed',
      );
      (register, _) = register.confirmFiledOnPortal(
        guestId: 'G1',
        recordedAt: DateTime.utc(2026, 12, 14, 18),
        filingReference: 'ACK',
      );
      return register;
    }

    test('an intact chain re-hashes and says how many entries it walked', () {
      final ChainCheck check = threeEntries().verify();
      expect(check.ok, isTrue);
      expect(check.entryCount, 3);
      expect(check.summary, contains('3 entries'));
    });

    test('each entry links to the one before it', () {
      final ForeignerRegister register = threeEntries();
      for (int i = 1; i < register.entries.length; i++) {
        expect(register.entries[i].prevHash, register.entries[i - 1].hash);
      }
    });

    test('mutating a serialised entry breaks the chain at its index', () {
      final ForeignerRegister register = threeEntries();
      final String json = jsonEncode(register.toJson());

      // Somebody edits the stored file: the guest's passport number is
      // changed, and the hash left alone.
      final String tampered = json.replaceFirst('L898902C3', 'Z999999Z9');
      expect(tampered, isNot(json));

      final ForeignerRegister reloaded = ForeignerRegister.fromJson(
        jsonDecode(tampered) as List<Object?>,
      );
      final ChainCheck check = reloaded.verify();
      expect(check.ok, isFalse);
      expect(check.brokenAtSeq, 0);
      expect(check.reason, contains('no longer hash'));
      expect(check.summary, contains('breaks at entry 0'));
    });

    test('mutating the hash itself also breaks the chain', () {
      final ForeignerRegister register = threeEntries();
      final List<Map<String, Object?>> raw = register.toJson();
      raw[1]['hash'] = 'deadbeef';
      final ChainCheck check = ForeignerRegister.fromJson(raw).verify();
      expect(check.ok, isFalse);
      expect(check.brokenAtSeq, 1);
    });

    test('removing an entry breaks the link, naming the gap', () {
      final ForeignerRegister register = threeEntries();
      final List<Map<String, Object?>> raw = register.toJson()..removeAt(1);
      final ChainCheck check = ForeignerRegister.fromJson(raw).verify();
      expect(check.ok, isFalse);
      expect(check.brokenAtSeq, 1);
      expect(check.reason, contains('numbered 2 but sits at position 1'));
    });

    test('an unchanged round trip through JSON still verifies', () {
      final ForeignerRegister register = threeEntries();
      final ForeignerRegister reloaded = ForeignerRegister.fromJson(
        jsonDecode(jsonEncode(register.toJson())) as List<Object?>,
      );
      expect(reloaded.verify().ok, isTrue);
      expect(reloaded.guests().single.filingReference, 'ACK');
    });

    test('an entry written under a newer canonical form is not called '
        'tampering', () {
      final ForeignerRegister register = threeEntries();
      final List<Map<String, Object?>> raw = register.toJson();
      raw[2]['version'] = 'cform-register-entry-v2';
      final ChainCheck check = ForeignerRegister.fromJson(raw).verify();
      expect(check.ok, isFalse);
      expect(check.brokenAtSeq, 2);
      expect(check.reason, contains('newer version of this tool'));
      expect(check.reason, contains('do not treat it as tampered with'));
    });

    test('the canonical form is tagged with its version', () {
      final RegisterEntry entry = threeEntries().entries.first;
      expect(entry.canonicalForm.split('\n').first, registerEntryVersion);
    });

    test('two entries that differ only in a value hash differently', () {
      final (_, RegisterEntry a) = ForeignerRegister.empty().prepare(
        values: completeDraft(passport: 'AAAAAAAA1'),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      final (_, RegisterEntry b) = ForeignerRegister.empty().prepare(
        values: completeDraft(passport: 'AAAAAAAA2'),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      expect(a.hash, isNot(b.hash));
    });

    test('a value cannot imitate a field boundary', () {
      final (_, RegisterEntry withNewline) = ForeignerRegister.empty().prepare(
        values: <String, String>{
          ...completeDraft(),
          'remarks': 'line one\nestablishment_name=Other Hotel',
        },
        passportDataSource: PassportDataSource.typedByOperator,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      expect(withNewline.canonicalForm, isNot(contains('line one\n')));
      expect(withNewline.computeHash(), withNewline.hash);
    });
  });

  group('reading a stored register', () {
    test('a missing field is a format error, not a silent empty entry', () {
      expect(
        () => RegisterEntry.fromJson(<String, Object?>{'seq': 0}),
        throwsA(isA<FormatException>()),
      );
    });

    test('an unknown entry kind is a format error', () {
      final (ForeignerRegister register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      final Map<String, Object?> raw = register.toJson().first;
      raw['kind'] = 'deleted';
      expect(
        () => RegisterEntry.fromJson(raw),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('masking in list views', () {
    test('a list view never carries the whole passport number', () {
      final (ForeignerRegister register, _) = ForeignerRegister.empty().prepare(
        values: completeDraft(),
        passportDataSource: PassportDataSource.mrzVerified,
        recordedAt: DateTime.utc(2026, 12, 14, 16),
      );
      final GuestView guest = register.guests().single;
      expect(guest.values['passport_number'], 'L898902C3');
      expect(guest.maskedValues['passport_number'], '******2C3');
      expect(guest.maskedValues['surname'], 'ERIKSSON');
    });
  });
}
