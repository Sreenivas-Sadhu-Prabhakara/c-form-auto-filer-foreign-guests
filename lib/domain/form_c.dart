/// **The one file that defines this tool's report layout.**
///
/// Since 1 September 2025 the report a keeper of accommodation sends for a
/// foreign guest is **Form III** under rule 17 of the Immigration and
/// Foreigners Rules, 2025 (see `law.dart`); before that it was Form C under the
/// Registration of Foreigners Act, 1939 and Rules, 1992. The file and its
/// identifiers keep the old "form C" name because the field keys below are
/// stored in every register entry and hashed into the chain: renaming them
/// would make every saved register fail to verify.
///
/// Form III as printed in the Gazette (G.S.R. 596(E)) lists: name and address
/// of the premises and its phone; the guest's full name as in the passport,
/// nationality, passport number, visa number or OCI number and type, contact
/// phone in India, email, other remarks; arrived from, date and time of
/// arrival, purpose of visit, previous place of stay; and date and time of
/// departure and next destination. The list below covers all of those, plus
/// passport and visa details hosts are usually asked for. The online portal
/// form may ask for more or in another order, so this is still **this tool's
/// own working layout**, and every screen and export that shows it carries
/// [layoutWarning]. Check it against the portal before you file.
library;

import 'law.dart';
import 'mrz.dart';

/// Bump this when the field list below changes. v1 was the Form C layout; v2
/// adds the Form III particulars v1 lacked.
const String formCLayoutVersion = 'working-layout-v2';

/// Shown on every screen that renders the layout, and printed at the top of
/// every export. Changing the wording here changes it everywhere.
const String layoutWarning =
    'Field layout: this tool\'s own working layout ($formCLayoutVersion). It '
    'covers the particulars printed in Form III of the Immigration and '
    'Foreigners Rules 2025, but the form on the portal may ask for more or in '
    'another order. Check every field against the portal before you file.';

/// The sentence that keeps the whole tool honest. Used in the app bar banner,
/// in every export header and in the README.
const String notSubmittedWarning =
    'This tool PREPARES and EXPORTS Form III data (Form C for stays '
    'before 1 September 2025). It does not submit anything, to any portal, '
    'ever. It holds no portal credentials and makes no network calls. You '
    'must file on the Bureau of Immigration portal (indianfrro.gov.in) '
    'yourself, within $arrivalReportHours hours of arrival and again within '
    '$departureReportHours hours of departure.';

/// Where a field's value is expected to come from.
enum FormCSource {
  /// Read from the passport MRZ, once every check digit has matched.
  passportMrz,

  /// Read off the visa sticker or the passport visual page by the operator.
  /// This tool does not read MRV visa zones (see [readPassportMrz]).
  operatorFromDocument,

  /// Facts about the stay and the establishment, which only the operator has.
  operatorAboutStay,

  /// Carried from the establishment settings.
  establishment,
}

/// One field of the working layout.
class FormCField {
  const FormCField({
    required this.key,
    required this.label,
    required this.source,
    this.requiredForDraft = false,
    this.sensitive = false,
    this.choices,
    this.hint = '',
    this.isDate = false,
  });

  /// Stable key. It appears in the stored register and in the hash chain, so
  /// renaming one is a breaking change - add a new key instead.
  final String key;

  final String label;
  final FormCSource source;

  /// A draft that is missing one of these is not offered for filing.
  final bool requiredForDraft;

  /// Masked in every list view. The register still holds the full value.
  final bool sensitive;

  /// When set, the stored value must be one of these keys. Validated here,
  /// not in the widget, so a stray selection cannot slip past the form.
  final Map<String, String>? choices;

  final String hint;

  /// Validated as `yyyy-MM-dd`.
  final bool isDate;
}

/// The working layout, in the order it is shown and exported.
const List<FormCField> formCFields = <FormCField>[
  FormCField(
    key: 'establishment_name',
    label: 'Name of hotel / establishment',
    source: FormCSource.establishment,
    requiredForDraft: true,
  ),
  FormCField(
    key: 'establishment_address',
    label: 'Address of the establishment (address in India)',
    source: FormCSource.establishment,
    requiredForDraft: true,
  ),
  FormCField(
    key: 'establishment_reference',
    label: 'Your establishment\'s reference on the portal',
    source: FormCSource.establishment,
    hint: 'Whatever identifier the portal asks you for. Left blank if none.',
  ),
  FormCField(
    key: 'establishment_phone',
    label: 'Phone / mobile number of the place of stay',
    source: FormCSource.establishment,
  ),
  FormCField(
    key: 'surname',
    label: 'Surname',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    hint:
        'MRZ transliteration drops apostrophes and turns hyphens into '
        'spaces. Correct the spelling against the passport visual page.',
  ),
  FormCField(
    key: 'given_names',
    label: 'Given names',
    source: FormCSource.passportMrz,
  ),
  FormCField(
    key: 'sex',
    label: 'Sex',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    choices: <String, String>{
      'M': 'Male (M)',
      'F': 'Female (F)',
      'X': 'Unspecified in the passport (<)',
    },
  ),
  FormCField(
    key: 'date_of_birth',
    label: 'Date of birth',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    isDate: true,
  ),
  FormCField(
    key: 'nationality_code',
    label: 'Nationality code as printed in the passport',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    hint: 'Three letters, exactly as the zone prints them.',
  ),
  FormCField(
    key: 'nationality_name',
    label: 'Nationality in words',
    source: FormCSource.operatorFromDocument,
    requiredForDraft: true,
    hint:
        'This tool ships no country-code table, so it will not guess which '
        'country a code means. Copy the nationality as printed on the '
        'passport data page.',
  ),
  FormCField(
    key: 'passport_number',
    label: 'Passport number',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    sensitive: true,
  ),
  FormCField(
    key: 'passport_issuing_state',
    label: 'Passport issuing state code',
    source: FormCSource.passportMrz,
  ),
  FormCField(
    key: 'passport_place_of_issue',
    label: 'Passport place of issue',
    source: FormCSource.operatorFromDocument,
    hint: 'Not in the MRZ. Copy it from the data page.',
  ),
  FormCField(
    key: 'passport_date_of_issue',
    label: 'Passport date of issue',
    source: FormCSource.operatorFromDocument,
    isDate: true,
    hint: 'Not in the MRZ. Copy it from the data page.',
  ),
  FormCField(
    key: 'passport_valid_until',
    label: 'Passport valid until',
    source: FormCSource.passportMrz,
    requiredForDraft: true,
    isDate: true,
  ),
  FormCField(
    key: 'visa_number',
    label: 'Visa number, or OCI card number',
    source: FormCSource.operatorFromDocument,
    sensitive: true,
    hint:
        'Typed from the visa or the OCI card. OCI cardholders must be '
        'reported too. This tool does not read MRV visa zones.',
  ),
  FormCField(
    key: 'visa_type',
    label: 'Visa type / category',
    source: FormCSource.operatorFromDocument,
    hint:
        'As printed on the visa, e.g. the class letter and wording. This '
        'tool keeps no list of visa categories and checks none of them.',
  ),
  FormCField(
    key: 'visa_place_of_issue',
    label: 'Visa place of issue',
    source: FormCSource.operatorFromDocument,
  ),
  FormCField(
    key: 'visa_date_of_issue',
    label: 'Visa date of issue',
    source: FormCSource.operatorFromDocument,
    isDate: true,
  ),
  FormCField(
    key: 'visa_valid_until',
    label: 'Visa valid until',
    source: FormCSource.operatorFromDocument,
    isDate: true,
  ),
  FormCField(
    key: 'arrival_in_india_date',
    label: 'Date of arrival in India',
    source: FormCSource.operatorFromDocument,
    isDate: true,
    hint: 'From the immigration stamp, not from this stay.',
  ),
  FormCField(
    key: 'arrival_in_india_place',
    label: 'Port / place of arrival in India',
    source: FormCSource.operatorFromDocument,
  ),
  FormCField(
    key: 'arrived_from',
    label: 'Arrived from',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'previous_place_of_stay',
    label: 'Previous place of stay',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'arrived_at_property_at',
    label: 'Date and time of arrival at this establishment',
    source: FormCSource.operatorAboutStay,
    requiredForDraft: true,
    hint:
        'What the guest states. Kept separate from the time this entry was '
        'recorded, which the app takes from the clock. It also decides the '
        'form: Form III from 1 September 2025, Form C before.',
  ),
  FormCField(
    key: 'expected_departure_date',
    label: 'Expected date of departure from this establishment',
    source: FormCSource.operatorAboutStay,
    isDate: true,
    hint:
        'A plan only. When the guest leaves, record the actual departure on '
        'the guest\'s page: it has its own 24-hour report.',
  ),
  FormCField(
    key: 'next_destination',
    label: 'Next destination / proceeding to',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'purpose_of_visit',
    label: 'Purpose of visit',
    source: FormCSource.operatorAboutStay,
    hint:
        'Form III offers: Tourism, Business, Employment, Medical, Student, '
        'Conference, Others (with details).',
  ),
  FormCField(
    key: 'contact_phone_in_india',
    label: 'Guest\'s contact phone in India',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'email',
    label: 'Guest\'s email',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'employed_in_india',
    label: 'Whether employed in India, and with whom',
    source: FormCSource.operatorAboutStay,
  ),
  FormCField(
    key: 'remarks',
    label: 'Remarks',
    source: FormCSource.operatorAboutStay,
  ),
];

/// Lookup by key, built once.
final Map<String, FormCField> formCFieldsByKey = <String, FormCField>{
  for (final FormCField f in formCFields) f.key: f,
};

/// The `arrived_at_property_at` format: `yyyy-MM-ddTHH:mm`, local time.
final RegExp _localDateTimePattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$',
);
final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Parses `yyyy-MM-dd`, returning null when it is not a real calendar date.
DateTime? parseIsoDate(String value) {
  final Match? m = _datePattern.firstMatch(value);
  if (m == null) return null;
  return _build(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
    0,
    0,
  );
}

/// Parses `yyyy-MM-ddTHH:mm` in local time, returning null when it is not a
/// real instant.
DateTime? parseLocalDateTime(String value) {
  final Match? m = _localDateTimePattern.firstMatch(value);
  if (m == null) return null;
  return _build(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
  );
}

DateTime? _build(int y, int mo, int d, int h, int mi) {
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59) return null;
  final DateTime t = DateTime(y, mo, d, h, mi);
  if (t.year != y || t.month != mo || t.day != d) return null; // 31 February
  return t;
}

String formatIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String formatLocalDateTime(DateTime t) =>
    '${formatIsoDate(t)}T${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';

/// Hides all but the last three characters of an identifier.
///
/// Used wherever a passport or visa number appears in a list. The full value
/// stays in the register and in exports, and never appears in a file name or
/// in a log line.
String maskIdentifier(String value) {
  final String v = value.trim();
  if (v.isEmpty) return '';
  if (v.length <= 3) return '*' * v.length;
  return '${'*' * (v.length - 3)}${v.substring(v.length - 3)}';
}

/// The values of one guest's report draft, keyed by [FormCField.key].
typedef FormCValues = Map<String, String>;

/// Same values, with every [FormCField.sensitive] field masked. This is what
/// list views are given, so the full number is never on a crowded screen.
FormCValues maskSensitive(FormCValues values) => <String, String>{
  for (final MapEntry<String, String> e in values.entries)
    e.key: (formCFieldsByKey[e.key]?.sensitive ?? false)
        ? maskIdentifier(e.value)
        : e.value,
};

/// Maps a verified passport MRZ onto the working layout.
///
/// Only called with [MrzFields], which only exists for a zone whose every
/// check digit matched. Fields the MRZ does not carry are left absent, for the
/// operator to fill.
FormCValues formCValuesFromMrz(MrzFields fields) => <String, String>{
  'surname': fields.surname,
  'given_names': fields.givenNames,
  'sex': switch (fields.sex) {
    MrzSex.male => 'M',
    MrzSex.female => 'F',
    MrzSex.unspecified => 'X',
  },
  'date_of_birth': formatIsoDate(fields.birthDate.resolved!),
  'nationality_code': fields.nationality,
  'passport_number': fields.documentNumber,
  'passport_issuing_state': fields.issuingState,
  'passport_valid_until': formatIsoDate(fields.expiryDate.resolved!),
};

/// A reason a draft is not ready. Shown in full; never a bare "invalid".
class FormCProblem {
  const FormCProblem(this.fieldKey, this.message);
  final String fieldKey;
  final String message;

  String get label => formCFieldsByKey[fieldKey]?.label ?? fieldKey;
}

/// Checks a draft against the working layout: unknown keys, missing required
/// fields, selections outside the allowed set, malformed dates.
///
/// Called before an entry is appended to the register, so a bad draft never
/// reaches the chain.
List<FormCProblem> validateFormCValues(FormCValues values) {
  final List<FormCProblem> problems = <FormCProblem>[];

  for (final String key in values.keys) {
    if (!formCFieldsByKey.containsKey(key)) {
      problems.add(
        FormCProblem(key, 'Not a field of $formCLayoutVersion: "$key".'),
      );
    }
  }

  for (final FormCField field in formCFields) {
    final String value = (values[field.key] ?? '').trim();

    if (field.requiredForDraft && value.isEmpty) {
      problems.add(
        FormCProblem(field.key, 'Needed before filing; still blank.'),
      );
      continue;
    }
    if (value.isEmpty) continue;

    final Map<String, String>? choices = field.choices;
    if (choices != null && !choices.containsKey(value)) {
      problems.add(
        FormCProblem(
          field.key,
          'Value "$value" is not one of ${choices.keys.join(', ')}.',
        ),
      );
    }
    if (field.isDate && parseIsoDate(value) == null) {
      problems.add(
        FormCProblem(field.key, 'Not a real date in yyyy-MM-dd form.'),
      );
    }
    if (field.key == 'arrived_at_property_at' &&
        parseLocalDateTime(value) == null) {
      problems.add(
        FormCProblem(
          field.key,
          'Not a real date and time in yyyy-MM-ddTHH:mm form.',
        ),
      );
    }
  }

  return problems;
}

/// The arrival the guest asserts, or null when it is absent or malformed.
DateTime? assertedArrival(FormCValues values) =>
    parseLocalDateTime(values['arrived_at_property_at'] ?? '');
