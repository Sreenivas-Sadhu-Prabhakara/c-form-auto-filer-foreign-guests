import 'package:cform_register/domain/mrz.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two complete TD3 zones whose check digits were worked out **by hand** with
/// the 7-3-1 rule, not by calling [mrzCheckDigit]. They are the independent
/// fixtures the check-digit code is measured against.
///
/// `specimen` is the ICAO Doc 9303 Part 4 example zone (ERIKSSON, ANNA MARIA,
/// Utopia). `obrien` was constructed for this test to carry a surname with an
/// apostrophe and a hyphen in it.
String _pad(String line) => line.padRight(Td3.lineLength, '<');

const String _specimenLine2 =
    'L898902C3' // passport number
    '6' //         check digit, by hand: 147+24+9+56+27+0+14+36+3 = 316 -> 6
    'UTO' //       nationality
    '740812' //    date of birth
    '2' //         check digit, by hand: 49+12+0+56+3+2 = 122 -> 2
    'F' //         sex
    '120415' //    date of expiry
    '9' //         check digit, by hand: 7+6+0+28+3+5 = 49 -> 9
    'ZE184226B<<<<<' // optional data
    '1' //         check digit, by hand: 245+42+1+56+12+2+14+18+11 = 401 -> 1
    '0'; //        composite check digit, by hand: 880 -> 0

final String specimenLine1 = _pad('P<UTOERIKSSON<<ANNA<MARIA');

const String _obrienLine2 =
    '123456789' //  passport number
    '7' //          by hand: 7+6+3+28+15+6+49+24+9 = 147 -> 7
    'GBR'
    '850315' //     date of birth
    '0' //          by hand: 56+15+0+21+3+5 = 100 -> 0
    'F'
    '301231' //     date of expiry
    '6' //          by hand: 21+0+1+14+9+1 = 46 -> 6
    '<<<<<<<<<<<<<<' // optional data, all filler
    '0' //          by hand: every filler is 0 -> 0
    '8'; //         composite, by hand: 308 -> 8

/// `O'BRIEN-SMITH` as ICAO transliterates it: the apostrophe is dropped and
/// the hyphen becomes one filler.
final String obrienLine1 = _pad('P<GBROBRIEN<SMITH<<MARY<JO');

/// Assembles a zone and fills its check digits **using** [mrzCheckDigit].
///
/// Only used for cases where the check digits are not what is under test -
/// a malformed date, an impossible sex character, odd name filler. The
/// check-digit arithmetic itself is tested against the hand-computed fixtures
/// above and the hand-computed table below.
String buildTd3Line2({
  String documentNumber = 'X123456Y<',
  String nationality = 'DEU',
  String birth = '900101',
  String sex = 'M',
  String expiry = '350101',
  String optional = '<<<<<<<<<<<<<<',
}) {
  final String head =
      documentNumber +
      (mrzCheckDigit(documentNumber) ?? '0') +
      nationality +
      birth +
      (mrzCheckDigit(birth) ?? '0') +
      sex +
      expiry +
      (mrzCheckDigit(expiry) ?? '0') +
      optional +
      (mrzCheckDigit(optional) ?? '0');
  final String composite =
      head.substring(0, 10) + head.substring(13, 20) + head.substring(21, 43);
  return head + (mrzCheckDigit(composite) ?? '0');
}

final DateTime fixedNow = DateTime(2026, 12, 15);

void main() {
  group('character values', () {
    test('digits, letters and the filler', () {
      expect(mrzCharValue('0'), 0);
      expect(mrzCharValue('9'), 9);
      expect(mrzCharValue('A'), 10);
      expect(mrzCharValue('Z'), 35);
      expect(mrzCharValue('<'), 0);
    });

    test('anything else is not an MRZ character', () {
      for (final String c in <String>['a', '!', '-', ' ', '', 'AB']) {
        expect(mrzCharValue(c), -1, reason: 'for "$c"');
      }
    });
  });

  group('check digit, against values computed by hand', () {
    // weights 7,3,1 repeating; sum mod 10.
    const Map<String, String> byHand = <String, String>{
      '': '0',
      '1': '7', //                 1*7 = 7
      'Z': '5', //                 35*7 = 245 -> 5
      'AB': '3', //                10*7 + 11*3 = 103 -> 3
      '000000': '0',
      '<<<<<<': '0', //            every filler is zero
      'L898902C3': '6', //         316
      '740812': '2', //            122
      '120415': '9', //            49
      '123456789': '7', //         147
      '850315': '0', //            100
      '301231': '6', //            46
      'ZE184226B<<<<<': '1', //    401
    };

    byHand.forEach((String field, String expected) {
      test('"$field" -> $expected', () {
        expect(mrzCheckDigit(field), expected);
      });
    });

    test('a field with a non-MRZ character has no check digit', () {
      expect(mrzCheckDigit('L89!902C3'), isNull);
      expect(mrzCheckDigit('abc'), isNull);
    });
  });

  group('resolving the century of a two-digit year', () {
    test('a date of birth is the most recent past year', () {
      expect(resolveMrzYear(74, now: fixedNow, basis: YearBasis.past), 1974);
      expect(resolveMrzYear(05, now: fixedNow, basis: YearBasis.past), 2005);
      expect(resolveMrzYear(26, now: fixedNow, basis: YearBasis.past), 2026);
      // 2027 has not happened, so '27' must be 1927.
      expect(resolveMrzYear(27, now: fixedNow, basis: YearBasis.past), 1927);
    });

    test('an expiry is the year nearest today', () {
      expect(
        resolveMrzYear(30, now: fixedNow, basis: YearBasis.nearToday),
        2030,
      );
      expect(
        resolveMrzYear(12, now: fixedNow, basis: YearBasis.nearToday),
        2012,
      );
      expect(
        resolveMrzYear(99, now: fixedNow, basis: YearBasis.nearToday),
        1999,
      );
    });
  });

  group('splitting names', () {
    test('the double filler separates surname from given names', () {
      final ({String givenNames, String surname}) n = splitMrzNames(
        'ERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<',
      );
      expect(n.surname, 'ERIKSSON');
      expect(n.givenNames, 'ANNA MARIA');
    });

    test('a hyphenated surname arrives as one filler and reads as a space', () {
      final ({String givenNames, String surname}) n = splitMrzNames(
        'OBRIEN<SMITH<<MARY<JO<<<<',
      );
      expect(n.surname, 'OBRIEN SMITH');
      expect(n.givenNames, 'MARY JO');
    });

    test('a surname with no given names still reads', () {
      final ({String givenNames, String surname}) n = splitMrzNames(
        'SINGH<<<<<<<<<',
      );
      expect(n.surname, 'SINGH');
      expect(n.givenNames, '');
    });
  });

  group('reading the ICAO 9303 specimen zone', () {
    late MrzRead read;

    setUp(() {
      read = readPassportMrz('$specimenLine1\n$_specimenLine2', now: fixedNow);
    });

    test('it reads, and every check digit matches', () {
      expect(read, isA<MrzReadOk>());
      final MrzFields f = (read as MrzReadOk).fields;
      expect(f.checks, hasLength(5));
      expect(f.checks.every((MrzCheckResult c) => c.ok), isTrue);
      expect(
        f.checks.map((MrzCheckResult c) => c.field),
        containsAll(<String>[
          'passport number',
          'date of birth',
          'date of expiry',
          'optional data',
          'composite',
        ]),
      );
    });

    test('the fields are the ones printed in the zone', () {
      final MrzFields f = (read as MrzReadOk).fields;
      expect(f.documentCode, 'P');
      expect(f.issuingState, 'UTO');
      expect(f.surname, 'ERIKSSON');
      expect(f.givenNames, 'ANNA MARIA');
      expect(f.documentNumber, 'L898902C3');
      expect(f.nationality, 'UTO');
      expect(f.sex, MrzSex.female);
      expect(f.optionalData, 'ZE184226B');
      expect(f.fullName, 'ERIKSSON, ANNA MARIA');
    });

    test('dates keep the raw zone digits beside the resolved date', () {
      final MrzFields f = (read as MrzReadOk).fields;
      expect(f.birthDate.raw, '740812');
      expect(f.birthDate.resolved, DateTime(1974, 8, 12));
      expect(f.expiryDate.raw, '120415');
      expect(f.expiryDate.resolved, DateTime(2012, 4, 15));
    });

    test('one unbroken 88-character paste reads the same', () {
      final MrzRead pasted = readPassportMrz(
        specimenLine1 + _specimenLine2,
        now: fixedNow,
      );
      expect(pasted, isA<MrzReadOk>());
      expect(
        (pasted as MrzReadOk).fields.documentNumber,
        (read as MrzReadOk).fields.documentNumber,
      );
    });

    test('lower case and stray spaces are tidied before reading', () {
      final MrzRead messy = readPassportMrz(
        '  ${specimenLine1.toLowerCase()}  \n\n ${_specimenLine2.toLowerCase()} \n',
        now: fixedNow,
      );
      expect(messy, isA<MrzReadOk>());
    });
  });

  group('reading a zone with an apostrophe-and-hyphen surname', () {
    test('it reads, and the name comes back with the filler expanded', () {
      final MrzRead read = readPassportMrz(
        '$obrienLine1\n$_obrienLine2',
        now: fixedNow,
      );
      expect(
        read,
        isA<MrzReadOk>(),
        reason: read is MrzReadFailed ? read.problems.join(' | ') : '',
      );
      final MrzFields f = (read as MrzReadOk).fields;
      expect(f.surname, 'OBRIEN SMITH');
      expect(f.givenNames, 'MARY JO');
      expect(f.documentNumber, '123456789');
      expect(f.birthDate.resolved, DateTime(1985, 3, 15));
      expect(f.expiryDate.resolved, DateTime(2030, 12, 31));
      // All-filler optional data reads as empty, not as a row of brackets.
      expect(f.optionalData, '');
    });
  });

  group('a failed read is a failure, never a partial success', () {
    test('one corrupted character in the passport number fails the read', () {
      final String corrupted = 'M${_specimenLine2.substring(1)}';
      final MrzRead read = readPassportMrz(
        '$specimenLine1\n$corrupted',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      final MrzReadFailed failed = read as MrzReadFailed;
      expect(
        failed.problems.join(' '),
        contains('passport number check digit does not match'),
      );
      // The composite digit covers the same characters, so it fails too.
      expect(failed.problems.join(' '), contains('composite check digit'));
    });

    test('a failed read reports no field value at all', () {
      final String corrupted = 'M${_specimenLine2.substring(1)}';
      final MrzRead read = readPassportMrz(
        '$specimenLine1\n$corrupted',
        now: fixedNow,
      );
      final String everythingSaid =
          (read as MrzReadFailed).problems.join(' ') +
          read.checks.map((MrzCheckResult c) => c.description).join(' ');
      for (final String secret in <String>[
        'M898902C3',
        'L898902C3',
        'ERIKSSON',
        'ANNA',
        'ZE184226B',
        '740812',
      ]) {
        expect(
          everythingSaid,
          isNot(contains(secret)),
          reason: 'a failure message must not carry "$secret"',
        );
      }
    });

    test('a truncated line fails and says so', () {
      final MrzRead read = readPassportMrz(
        '$specimenLine1\n${_specimenLine2.substring(0, 40)}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.single,
        allOf(contains('40 characters'), contains('exactly 44')),
      );
    });

    test('a three-line zone is refused, not re-sliced as a passport', () {
      final MrzRead read = readPassportMrz(
        'I<UTOD231458907<<<<<<<<<<<<<<<\n'
        '7408122F1204159UTO<<<<<<<<<<<6\n'
        'ERIKSSON<<ANNA<MARIA<<<<<<<<<<',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.single,
        allOf(contains('3 line(s)'), contains('TD1'), contains('MRV')),
      );
    });

    test('empty input fails rather than reading as a blank passport', () {
      expect(readPassportMrz('   \n  ', now: fixedNow), isA<MrzReadFailed>());
    });

    test('a character that cannot appear in a zone fails the read', () {
      final String bad = _specimenLine2.replaceRange(2, 3, '!');
      final MrzRead read = readPassportMrz(
        '$specimenLine1\n$bad',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.first,
        contains('not an MRZ character'),
      );
    });

    test('a document code other than P is refused', () {
      final MrzRead read = readPassportMrz(
        '${_pad('V<UTOERIKSSON<<ANNA<MARIA')}\n${buildTd3Line2()}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.join(' '),
        contains('reads passports only'),
      );
    });

    test('an impossible date fails even when its check digit is right', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n${buildTd3Line2(birth: '901301')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.join(' '),
        contains('not a real YYMMDD date'),
      );
    });

    test('31 February fails', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n${buildTd3Line2(birth: '900231')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
    });

    test('a filler in the date group is not read as a date', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n${buildTd3Line2(birth: '9001<1')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
    });

    test('an unknown sex character fails', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n${buildTd3Line2(sex: 'Q')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.join(' '),
        contains('sex position'),
      );
    });

    test('a zone with no surname fails', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEU')}\n${buildTd3Line2()}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadFailed>());
      expect(
        (read as MrzReadFailed).problems.join(' '),
        contains('No surname'),
      );
    });
  });

  group('filler handling', () {
    test('the filler in a short passport number is dropped from the value', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n'
        '${buildTd3Line2(documentNumber: 'C01X0006<')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadOk>());
      expect((read as MrzReadOk).fields.documentNumber, 'C01X0006');
    });

    test('an unspecified sex reads as unspecified, not as missing', () {
      final MrzRead read = readPassportMrz(
        '${_pad('P<DEUMUSTERMANN<<ERIKA')}\n${buildTd3Line2(sex: '<')}',
        now: fixedNow,
      );
      expect(read, isA<MrzReadOk>());
      expect((read as MrzReadOk).fields.sex, MrzSex.unspecified);
    });
  });
}
