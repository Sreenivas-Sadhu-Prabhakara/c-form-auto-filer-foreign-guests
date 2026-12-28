/// Which report the law asks for, and by when. Every name, date and limit the
/// app states about the law is here, once, with its source.
///
/// From 1 September 2025 the Immigration and Foreigners Act, 2025 (13 of 2025)
/// and the Immigration and Foreigners Rules, 2025 (G.S.R. 596(E), published and
/// in force on 1 September 2025) replace the Registration of Foreigners Act,
/// 1939 and the Registration of Foreigners Rules, 1992. Form C is gone: the
/// keeper of any accommodation (hotel, homestay, paying guest house, tent,
/// rented room...; hospitals under rule 18) sends Form III.
/// Source, read 28 December 2026:
/// https://www.thc.nic.in/Central%20Governmental%20Rules/Immigration%20and%20Foreigners%20Rules,%202025..pdf
///
/// The guest's arrival at the property decides which form a stay is reported
/// on. A departure on or after 1 September 2025 falls under rule 17(6).
library;

/// The day the 2025 Act and Rules took effect (local date).
final DateTime rules2025From = DateTime(2025, 9, 1);

/// Rule 17(5): Form III "as soon as may be but not beyond twenty-four hours"
/// after the foreigner arrives.
const int arrivalReportHours = 24;

/// Rule 17(6): departure details within twenty-four hours of departure.
const int departureReportHours = 24;

/// Rule 17(1): the signed record is kept electronically for at least a year.
const String retentionRule =
    'Rule 17(1), Immigration and Foreigners Rules 2025: the particulars of '
    'every foreigner, including an Overseas Citizen of India (OCI) '
    'cardholder, signed by the guest on arrival and at departure, must be '
    'kept electronically for at least one year and shown on demand to the '
    'Registration Officer, a District Magistrate or police officer not below '
    'Head Constable. This app keeps every entry (it has no delete) but does '
    'not capture the guest\'s signature: keep the signed record as well.';

/// Who must be reported. Shown wherever the app says what it is for.
const String whoIsCovered =
    'Every foreigner who stays, including an Overseas Citizen of India (OCI) '
    'cardholder.';

/// One reporting regime: the form and the law behind it.
class ReportingRegime {
  const ReportingRegime._({
    required this.formName,
    required this.law,
    required this.statesWindow,
  });

  /// "Form III" or "Form C".
  final String formName;

  /// The instrument, by name.
  final String law;

  /// True when the law gives the 24-hour arrival limit this app counts
  /// against. For Form C stays the window is the operator's own figure.
  final bool statesWindow;

  bool get isForm3 => identical(this, form3);
}

const ReportingRegime form3 = ReportingRegime._(
  formName: 'Form III',
  law:
      'Immigration and Foreigners Act 2025 and Immigration and Foreigners '
      'Rules 2025, rule 17 (rule 18 for hospitals)',
  statesWindow: true,
);

const ReportingRegime formC = ReportingRegime._(
  formName: 'Form C',
  law:
      'Registration of Foreigners Act 1939 and Registration of Foreigners '
      'Rules 1992 (repealed on 1 September 2025)',
  statesWindow: false,
);

/// The regime for a stay whose guest arrived at the property at [arrival].
/// With no arrival recorded, the current law.
ReportingRegime regimeFor(DateTime? arrival) =>
    arrival != null && arrival.isBefore(rules2025From) ? formC : form3;

/// Whether a departure at [departure] must be reported under rule 17(6).
bool departureMustBeReported(DateTime departure) =>
    !departure.isBefore(rules2025From);
