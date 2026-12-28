/// Reading the machine-readable zone of a passport, per ICAO Doc 9303.
///
/// Scope: the **TD3 passport MRZ only** - two lines of exactly 44 characters.
/// ICAO 9303 also defines TD1 (three lines of 30), TD2 (two lines of 36) and
/// the MRV visa formats, whose field positions and check digits differ. This
/// tool does not read those, and says so rather than guessing: feeding a TD1,
/// TD2 or MRV zone in here is reported as an unreadable zone, never
/// mis-sliced into passport fields.
///
/// Everything here is pure Dart and has no idea what a Form III is.
library;

/// The one place the TD3 geometry is written down.
///
/// Positions are 1-based in ICAO 9303; the constants below are 0-based
/// substring bounds, with the 1-based range in the comment.
class Td3 {
  Td3._();

  static const int lineLength = 44;
  static const int lineCount = 2;

  // Line 1
  static const int documentCode = 0; //  1      'P' for a passport
  static const int issuingStateStart = 2; //  3-5
  static const int issuingStateEnd = 5;
  static const int namesStart = 5; //  6-44

  // Line 2
  static const int docNumberStart = 0; //  1-9
  static const int docNumberEnd = 9;
  static const int docNumberCheck = 9; // 10
  static const int nationalityStart = 10; // 11-13
  static const int nationalityEnd = 13;
  static const int birthStart = 13; // 14-19
  static const int birthEnd = 19;
  static const int birthCheck = 19; // 20
  static const int sex = 20; // 21
  static const int expiryStart = 21; // 22-27
  static const int expiryEnd = 27;
  static const int expiryCheck = 27; // 28
  static const int optionalStart = 28; // 29-42
  static const int optionalEnd = 42;
  static const int optionalCheck = 42; // 43
  static const int compositeCheck = 43; // 44
}

/// The value of one MRZ character for check-digit arithmetic:
/// digits are themselves, `A`-`Z` are 10-35, the filler `<` is 0.
/// Anything else is not an MRZ character and returns -1.
int mrzCharValue(String character) {
  if (character.length != 1) return -1;
  if (character == '<') return 0;
  final int code = character.codeUnitAt(0);
  if (code >= 0x30 && code <= 0x39) return code - 0x30; // '0'-'9'
  if (code >= 0x41 && code <= 0x5A) return code - 0x41 + 10; // 'A'-'Z'
  return -1;
}

/// The ICAO 9303 check digit for [field]: each character's value times the
/// repeating weights 7, 3, 1, summed, modulo 10.
///
/// Returns null when [field] holds a character that is not an MRZ character,
/// because an unreadable field has no check digit - it has a problem.
String? mrzCheckDigit(String field) {
  const List<int> weights = <int>[7, 3, 1];
  int sum = 0;
  for (int i = 0; i < field.length; i++) {
    final int value = mrzCharValue(field[i]);
    if (value < 0) return null;
    sum += value * weights[i % 3];
  }
  return (sum % 10).toString();
}

/// One check digit that was examined, kept so the UI can show the operator
/// exactly which part of the zone did not add up.
class MrzCheckResult {
  const MrzCheckResult({
    required this.field,
    required this.expected,
    required this.printed,
  });

  /// Which ICAO field the digit covers, e.g. `passport number`.
  final String field;

  /// What the 7-3-1 rule computes from the characters, or null when the
  /// characters are not readable at all.
  final String? expected;

  /// What is actually printed in the check-digit position.
  final String printed;

  bool get ok => expected != null && expected == printed;

  /// Deliberately free of any field value: this string reaches the screen and
  /// must never carry a passport number.
  String get description => ok
      ? '$field check digit matches'
      : '$field check digit does not match '
            '(printed "$printed", zone computes '
            '"${expected ?? 'nothing readable'}")';
}

/// How this tool decided which century a two-digit MRZ year belongs to.
enum YearBasis {
  /// A date of birth is in the past.
  past,

  /// A passport expiry sits within a decade or so of today.
  nearToday,
}

/// ICAO 9303 writes years as two digits and does not state the century, so
/// the century is an inference, not a reading. This tool makes exactly one,
/// documented here, and always keeps the raw six digits beside the result.
///
/// - [YearBasis.past]: the most recent 19xx/20xx year at or before [now].
/// - [YearBasis.nearToday]: whichever of 19xx/20xx/21xx falls closest to [now].
int resolveMrzYear(
  int twoDigitYear, {
  required DateTime now,
  required YearBasis basis,
}) {
  switch (basis) {
    case YearBasis.past:
      final int thisCentury = 2000 + twoDigitYear;
      return thisCentury <= now.year ? thisCentury : 1900 + twoDigitYear;
    case YearBasis.nearToday:
      int best = 1900 + twoDigitYear;
      for (final int candidate in <int>[
        2000 + twoDigitYear,
        2100 + twoDigitYear,
      ]) {
        if ((candidate - now.year).abs() < (best - now.year).abs()) {
          best = candidate;
        }
      }
      return best;
  }
}

/// A `YYMMDD` group out of the zone, kept raw as well as resolved so the
/// operator can always see what the passport actually prints.
class MrzDate {
  const MrzDate({required this.raw, required this.resolved});

  final String raw;

  /// Null when `YYMMDD` is not a real calendar date.
  final DateTime? resolved;

  bool get valid => resolved != null;
}

MrzDate? _readDate(
  String raw, {
  required DateTime now,
  required YearBasis basis,
}) {
  if (raw.length != 6) return null;
  for (int i = 0; i < 6; i++) {
    final int code = raw.codeUnitAt(i);
    // A filler or a letter in a date group is not a date.
    if (code < 0x30 || code > 0x39) {
      return null;
    }
  }
  final int yy = int.parse(raw.substring(0, 2));
  final int mm = int.parse(raw.substring(2, 4));
  final int dd = int.parse(raw.substring(4, 6));
  if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return null;
  final int year = resolveMrzYear(yy, now: now, basis: basis);
  final DateTime candidate = DateTime(year, mm, dd);
  // DateTime rolls 31 February forward instead of refusing it.
  if (candidate.year != year || candidate.month != mm || candidate.day != dd) {
    return null;
  }
  return MrzDate(raw: raw, resolved: candidate);
}

/// The sex character of the zone. `<` means the passport leaves it unspecified.
enum MrzSex { male, female, unspecified }

MrzSex? _readSex(String character) => switch (character) {
  'M' => MrzSex.male,
  'F' => MrzSex.female,
  '<' || 'X' => MrzSex.unspecified,
  _ => null,
};

/// What a passport MRZ says, once every check digit in it has matched.
///
/// An instance of this class only ever exists for a zone that read cleanly -
/// see [MrzReadFailed] for the other case.
class MrzFields {
  const MrzFields({
    required this.documentCode,
    required this.issuingState,
    required this.surname,
    required this.givenNames,
    required this.documentNumber,
    required this.nationality,
    required this.birthDate,
    required this.sex,
    required this.expiryDate,
    required this.optionalData,
    required this.checks,
  });

  /// `P`, or `P` plus a sub-type letter.
  final String documentCode;

  /// Three-letter issuing state code, exactly as printed. This tool ships no
  /// country-code table, so it is never expanded into a country name.
  final String issuingState;

  /// Fillers expanded: `OBRIEN<SMITH` reads as `OBRIEN SMITH`.
  final String surname;
  final String givenNames;

  final String documentNumber;

  /// Three-letter nationality code, exactly as printed. Not expanded.
  final String nationality;

  final MrzDate birthDate;
  final MrzSex sex;
  final MrzDate expiryDate;

  /// ICAO's optional-data field: many states put a personal number here,
  /// many leave it as filler.
  final String optionalData;

  /// Every check digit examined, all of them matching.
  final List<MrzCheckResult> checks;

  String get fullName => givenNames.isEmpty ? surname : '$surname, $givenNames';
}

/// The result of reading a zone. Either every check digit matched and you get
/// [MrzReadOk], or you get [MrzReadFailed] and **no field values at all**.
///
/// That asymmetry is the point of this file. A passport MRZ with a failed
/// check digit has been mis-read, mis-keyed or tampered with; handing back
/// "most of" the passport number invites it to be filed as if it were
/// confirmed. A failed read is a failure, not a partial success.
sealed class MrzRead {
  const MrzRead();
}

class MrzReadOk extends MrzRead {
  const MrzReadOk(this.fields);
  final MrzFields fields;
}

class MrzReadFailed extends MrzRead {
  const MrzReadFailed(this.problems, {this.checks = const <MrzCheckResult>[]});

  /// Plain sentences for the operator. None of them contains a field value.
  final List<String> problems;

  /// The check digits that were reached before the read was abandoned, so the
  /// UI can point at the group that is wrong. Values are never included.
  final List<MrzCheckResult> checks;
}

/// Splits pasted text into MRZ lines. Accepts real line breaks, and also one
/// unbroken 88-character run, which is what most copy-paste produces.
List<String> mrzLines(String input) {
  final List<String> lines = input
      .toUpperCase()
      .split(RegExp(r'[\r\n]+'))
      .map((String l) => l.replaceAll(RegExp(r'[ \t]'), ''))
      .where((String l) => l.isNotEmpty)
      .toList();
  if (lines.length == 1 &&
      lines.first.length == Td3.lineLength * Td3.lineCount) {
    final String one = lines.first;
    return <String>[
      one.substring(0, Td3.lineLength),
      one.substring(Td3.lineLength),
    ];
  }
  return lines;
}

/// Expands MRZ name filler: `<<` separates surname from given names, a single
/// `<` is a space inside either part.
///
/// ICAO 9303 transliteration drops apostrophes entirely (`O'BRIEN` is printed
/// `OBRIEN`) and renders a hyphen as one filler (`SMITH-JONES` is printed
/// `SMITH<JONES`), so neither character can be recovered from the zone. The
/// operator corrects the spelling against the visual page; this function only
/// undoes the filler.
({String surname, String givenNames}) splitMrzNames(String namesField) {
  final int separator = namesField.indexOf('<<');
  final String rawSurname = separator >= 0
      ? namesField.substring(0, separator)
      : namesField;
  final String rawGiven = separator >= 0
      ? namesField.substring(separator + 2)
      : '';
  String tidy(String part) =>
      part.replaceAll('<', ' ').trim().replaceAll(RegExp(r' {2,}'), ' ');
  return (surname: tidy(rawSurname), givenNames: tidy(rawGiven));
}

/// Reads a TD3 passport MRZ.
///
/// [now] fixes the century inference (see [resolveMrzYear]) and is passed in
/// rather than read from the clock so the behaviour is testable.
MrzRead readPassportMrz(String input, {required DateTime now}) {
  final List<String> lines = mrzLines(input);
  final List<String> problems = <String>[];

  if (lines.isEmpty) {
    return const MrzReadFailed(<String>[
      'Nothing to read: no MRZ lines found.',
    ]);
  }
  if (lines.length != Td3.lineCount) {
    return MrzReadFailed(<String>[
      'This tool reads the two-line, 44-character passport zone (ICAO 9303 '
          'TD3). The text given has ${lines.length} line(s). Three-line TD1 '
          'cards, 36-character TD2 cards and MRV visa stickers use different '
          'field positions and are not read here - enter those by hand.',
    ]);
  }
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].length != Td3.lineLength) {
      problems.add(
        'Line ${i + 1} is ${lines[i].length} characters; a TD3 line is '
        'exactly ${Td3.lineLength}. A truncated or padded zone is not read.',
      );
    }
  }
  if (problems.isNotEmpty) return MrzReadFailed(problems);

  final String l1 = lines[0];
  final String l2 = lines[1];

  for (int i = 0; i < Td3.lineCount; i++) {
    for (int j = 0; j < Td3.lineLength; j++) {
      if (mrzCharValue(lines[i][j]) < 0) {
        problems.add(
          'Line ${i + 1} position ${j + 1} is not an MRZ character '
          '(only A-Z, 0-9 and the filler < appear in a zone).',
        );
      }
    }
  }
  if (problems.isNotEmpty) {
    return MrzReadFailed(problems.take(6).toList());
  }

  if (l1[Td3.documentCode] != 'P') {
    problems.add(
      'The document code is "${l1[Td3.documentCode]}", not "P". This tool '
      'reads passports only.',
    );
  }

  final String documentNumber = l2.substring(
    Td3.docNumberStart,
    Td3.docNumberEnd,
  );
  final String birthRaw = l2.substring(Td3.birthStart, Td3.birthEnd);
  final String expiryRaw = l2.substring(Td3.expiryStart, Td3.expiryEnd);
  final String optionalData = l2.substring(Td3.optionalStart, Td3.optionalEnd);

  final String compositeInput =
      l2.substring(Td3.docNumberStart, Td3.docNumberCheck + 1) +
      l2.substring(Td3.birthStart, Td3.birthCheck + 1) +
      l2.substring(Td3.expiryStart, Td3.optionalCheck + 1);

  final List<MrzCheckResult> checks = <MrzCheckResult>[
    MrzCheckResult(
      field: 'passport number',
      expected: mrzCheckDigit(documentNumber),
      printed: l2[Td3.docNumberCheck],
    ),
    MrzCheckResult(
      field: 'date of birth',
      expected: mrzCheckDigit(birthRaw),
      printed: l2[Td3.birthCheck],
    ),
    MrzCheckResult(
      field: 'date of expiry',
      expected: mrzCheckDigit(expiryRaw),
      printed: l2[Td3.expiryCheck],
    ),
    MrzCheckResult(
      field: 'optional data',
      expected: mrzCheckDigit(optionalData),
      printed: l2[Td3.optionalCheck],
    ),
    MrzCheckResult(
      field: 'composite',
      expected: mrzCheckDigit(compositeInput),
      printed: l2[Td3.compositeCheck],
    ),
  ];

  for (final MrzCheckResult check in checks) {
    if (!check.ok) problems.add(check.description);
  }

  final MrzDate? birthDate = _readDate(
    birthRaw,
    now: now,
    basis: YearBasis.past,
  );
  if (birthDate == null) {
    problems.add('The date of birth group is not a real YYMMDD date.');
  }
  final MrzDate? expiryDate = _readDate(
    expiryRaw,
    now: now,
    basis: YearBasis.nearToday,
  );
  if (expiryDate == null) {
    problems.add('The date of expiry group is not a real YYMMDD date.');
  }
  final MrzSex? sex = _readSex(l2[Td3.sex]);
  if (sex == null) {
    problems.add(
      'The sex position reads "${l2[Td3.sex]}"; a zone holds M, F or the '
      'filler <.',
    );
  }

  final ({String surname, String givenNames}) names = splitMrzNames(
    l1.substring(Td3.namesStart),
  );
  if (names.surname.isEmpty) {
    problems.add('No surname could be read out of line 1.');
  }

  if (problems.isNotEmpty) {
    return MrzReadFailed(problems, checks: checks);
  }

  return MrzReadOk(
    MrzFields(
      documentCode: l1.substring(0, 2).replaceAll('<', ''),
      issuingState: l1
          .substring(Td3.issuingStateStart, Td3.issuingStateEnd)
          .replaceAll('<', ''),
      surname: names.surname,
      givenNames: names.givenNames,
      documentNumber: documentNumber.replaceAll('<', ''),
      nationality: l2
          .substring(Td3.nationalityStart, Td3.nationalityEnd)
          .replaceAll('<', ''),
      birthDate: birthDate!,
      sex: sex!,
      expiryDate: expiryDate!,
      optionalData: optionalData.replaceAll('<', ''),
      checks: checks,
    ),
  );
}
