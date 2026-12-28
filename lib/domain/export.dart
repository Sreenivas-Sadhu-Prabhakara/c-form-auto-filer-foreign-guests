/// Exports: a report sheet for one guest (Form III, or Form C for a stay that
/// began before 1 September 2025), and a CSV of the register.
///
/// Every export carries the same three statements at the top, taken from
/// [notSubmittedWarning], [layoutWarning] and [reportingWindowCaveat], so a
/// sheet that has been printed, mailed or filed away still says what it is.
///
/// Nothing here sends anything. These functions return strings; the caller
/// writes them to a file the operator chose.
library;

import 'form_c.dart';
import 'law.dart';
import 'register.dart';
import 'settings.dart';

/// `PREPARED` once the operator has confirmed the layout and the window,
/// `DRAFT` until then. Exports are not offered at all while blocked
/// ([OperatorSettings.exportsAllowed]), so `DRAFT` only appears on a sheet
/// produced by a caller that bypassed the guard.
String exportStamp(OperatorSettings settings) =>
    settings.exportsAllowed ? 'PREPARED - NOT SUBMITTED' : 'DRAFT - UNCHECKED';

/// File name for an export. Deliberately carries no passport number, no visa
/// number and no guest name - only the form, the internal register id and the
/// clock.
String exportFileName({
  required String kind,
  required DateTime now,
  String? guestId,
  ReportingRegime? regime,
}) {
  final String stamp =
      '${formatIsoDate(now)}-'
      '${now.hour.toString().padLeft(2, '0')}'
      '${now.minute.toString().padLeft(2, '0')}';
  final String middle = guestId == null ? '' : '-$guestId';
  final String form = regime == null
      ? 'foreign-guest'
      : regime.isForm3
      ? 'form-iii'
      : 'form-c';
  return '$form-$kind$middle-$stamp';
}

List<String> _preamble(OperatorSettings settings, String title) => <String>[
  '$title - ${exportStamp(settings)}',
  notSubmittedWarning,
  layoutWarning,
  reportingWindowCaveat,
];

/// A field-by-field sheet for one guest, in the working layout's order.
String formCDraftSheet({
  required GuestView guest,
  required OperatorSettings settings,
  required ChainCheck chain,
  required DateTime now,
}) {
  final ReportingRegime regime = regimeFor(assertedArrival(guest.values));
  final DepartureStatus departure = departureStatus(guest, now);
  final StringBuffer out = StringBuffer();
  for (final String line in _preamble(
    settings,
    '${regime.formName.toUpperCase()} DATA',
  )) {
    out.writeln(line);
    out.writeln();
  }
  out.writeln('Form for this stay     : ${regime.formName}, ${regime.law}');
  out.writeln('-' * 72);
  out.writeln('Register id            : ${guest.guestId}');
  out.writeln('Prepared at (UTC)      : ${guest.preparedAt.toIso8601String()}');
  out.writeln('Entry in force         : ${guest.effectiveSeq}');
  out.writeln(
    'Corrections            : '
    '${guest.corrected ? guest.correctionSeqs.join(', ') : 'none'}',
  );
  out.writeln(
    'Passport fields from   : '
    '${guest.passportDataSource == PassportDataSource.mrzVerified ? 'a passport MRZ whose every ICAO 9303 check digit matched' : 'typed by the operator, no MRZ check digits verified'}',
  );
  out.writeln(
    'Filed on the portal    : '
    '${guest.filingConfirmed ? 'operator confirmed at ${guest.filedAt!.toIso8601String()} (ref ${guest.filingReference})' : 'NOT confirmed by the operator'}',
  );
  out.writeln(
    'Departure              : '
    '${guest.departed ? formatLocalDateTime(guest.departedAt!) : 'not recorded'}',
  );
  out.writeln('Departure report       : ${departure.headline}');
  if (guest.departureReported) {
    out.writeln(
      'Departure reported     : operator confirmed at '
      '${guest.departureReportedAt!.toIso8601String()} '
      '(ref ${guest.departureReference})',
    );
  }
  out.writeln('Register chain         : ${chain.summary}');
  out.writeln('Sheet produced (local) : ${formatLocalDateTime(now)}');
  out.writeln('-' * 72);
  out.writeln();

  for (final FormCField field in formCFields) {
    final String value = (guest.values[field.key] ?? '').trim();
    out.writeln('${field.label}:');
    out.writeln('  ${value.isEmpty ? '(blank)' : value}');
  }

  out.writeln();
  out.writeln('-' * 72);
  out.writeln(
    'End of sheet. This file has not been sent anywhere. File it yourself on '
    'the Bureau of Immigration portal (indianfrro.gov.in).',
  );
  return out.toString();
}

String _csvField(String value) {
  if (value.contains(RegExp('[",\r\n]'))) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _csvRow(List<String> cells) => cells.map(_csvField).join(',');

/// The whole register as CSV, one row per guest as it currently reads.
///
/// The preamble rows are comments in the sense that they are plain rows a
/// human reads; a spreadsheet will show them as text in the first column,
/// which is the point - the warning must survive the trip.
String registerCsv({
  required List<GuestView> guests,
  required OperatorSettings settings,
  required ChainCheck chain,
  required DateTime now,
}) {
  final StringBuffer out = StringBuffer();
  for (final String line in _preamble(
    settings,
    'FOREIGN GUEST REPORT DATA (Form III; Form C for stays before 1 September '
    '2025)',
  )) {
    out.writeln(_csvRow(<String>[line]));
  }
  out.writeln(_csvRow(<String>[chain.summary]));
  out.writeln(
    _csvRow(<String>['Exported (local clock): ${formatLocalDateTime(now)}']),
  );
  out.writeln(
    _csvRow(<String>[
      'Arrival report: $arrivalReportHours hours for Form III stays (your '
          'own target: ${settings.reportingWindowHours} hours, used when '
          'shorter, and for Form C stays). Departure report: '
          '$departureReportHours hours.',
    ]),
  );
  out.writeln();

  out.writeln(
    _csvRow(<String>[
      'register_id',
      'form',
      'prepared_at_utc',
      'entry_in_force',
      'entry_hash',
      'corrections',
      'passport_fields_from',
      'filing_confirmed_at_utc',
      'filing_reference',
      'window_status',
      'departed_at',
      'departure_reported_at_utc',
      'departure_reference',
      'departure_status',
      for (final FormCField f in formCFields) f.key,
    ]),
  );

  for (final GuestView g in guests) {
    final WindowStatus status = reportingStatus(g, settings, now);
    out.writeln(
      _csvRow(<String>[
        g.guestId,
        status.regime.formName,
        g.preparedAt.toIso8601String(),
        '${g.effectiveSeq}',
        g.entryHash,
        g.correctionSeqs.join(' '),
        g.passportDataSource == PassportDataSource.mrzVerified
            ? 'mrz_verified'
            : 'typed_by_operator',
        g.filedAt?.toIso8601String() ?? '',
        g.filingReference,
        status.headline,
        g.departed ? formatLocalDateTime(g.departedAt!) : '',
        g.departureReportedAt?.toIso8601String() ?? '',
        g.departureReference,
        departureStatus(g, now).headline,
        for (final FormCField f in formCFields) g.values[f.key] ?? '',
      ]),
    );
  }

  if (guests.isEmpty) {
    out.writeln(
      _csvRow(<String>[
        'The register holds no guests. That means nothing has been entered '
            'here, not that nothing is due.',
      ]),
    );
  }

  return out.toString();
}
