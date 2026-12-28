/// What the operator configures, and the arithmetic that follows from it:
/// how long is left to report an arrival, and a departure.
///
/// For a stay from 1 September 2025 the arrival limit is the law's: Form III
/// within 24 hours of arrival (rule 17(5)), and departure details within 24
/// hours of departure (rule 17(6)); see `law.dart`. The operator may keep a
/// shorter target of their own, never a longer one. For a Form C stay before
/// that day, the window is still the operator's own figure, because the old
/// rule's computation was not sourced for this tool.
library;

import 'form_c.dart';
import 'law.dart';
import 'register.dart';

/// Shown next to the window figure everywhere it appears.
const String reportingWindowCaveat =
    'Rule 17 of the Immigration and Foreigners Rules 2025: Form III within '
    '$arrivalReportHours hours of the guest\'s arrival, and the departure '
    'details within $departureReportHours hours of departure. $whoIsCovered '
    'For stays before 1 September 2025 (Form C) the countdown uses the figure '
    'you set, which is not a rule this tool knows.';

/// The starting figure, the law's own.
const int defaultReportingWindowHours = arrivalReportHours;

class OperatorSettings {
  const OperatorSettings({
    this.establishmentName = '',
    this.establishmentAddress = '',
    this.establishmentReference = '',
    this.establishmentPhone = '',
    this.reportingWindowHours = defaultReportingWindowHours,
    this.layoutCheckedVersion = '',
    this.reportingWindowChecked = false,
  });

  final String establishmentName;
  final String establishmentAddress;
  final String establishmentReference;
  final String establishmentPhone;

  /// Hours from the asserted arrival within which the operator intends to
  /// report: their own target. For a Form III stay it counts only when
  /// shorter than the law's 24 hours ([windowHoursFor]).
  final int reportingWindowHours;

  /// The layout version the operator states they compared with the portal
  /// form. A tick given for an older layout does not carry over.
  final String layoutCheckedVersion;

  bool get layoutCheckedAgainstPortal =>
      layoutCheckedVersion == formCLayoutVersion;

  /// The operator states they have read the reporting rules.
  final bool reportingWindowChecked;

  /// The hours this stay is counted against.
  int windowHoursFor(ReportingRegime regime) =>
      regime.statesWindow && reportingWindowHours > arrivalReportHours
      ? arrivalReportHours
      : reportingWindowHours;

  /// Saved figures the law has moved past, each said in full. A file saved
  /// before the Form III update may hold them; the app names them and offers
  /// one action rather than change them silently.
  List<String> get outdated => <String>[
    if (reportingWindowHours > arrivalReportHours)
      'Your saved reporting window is $reportingWindowHours hours. Since 1 '
          'September 2025 rule 17(5) sets $arrivalReportHours hours from '
          'arrival, so countdowns for stays from that day use '
          '$arrivalReportHours hours. Your figure still applies to Form C '
          'stays before it.',
    if (layoutCheckedVersion.isNotEmpty && !layoutCheckedAgainstPortal)
      'You checked the field layout $layoutCheckedVersion against the portal. '
          'The layout is now $formCLayoutVersion, with the Form III '
          'particulars added, so exports stay shut until you check it again '
          'in Settings.',
  ];

  /// The establishment fields of the working layout.
  FormCValues get establishmentValues => <String, String>{
    'establishment_name': establishmentName,
    'establishment_address': establishmentAddress,
    'establishment_reference': establishmentReference,
    if (establishmentPhone.trim().isNotEmpty)
      'establishment_phone': establishmentPhone,
  };

  /// Why an export is not offered yet. Empty means it is.
  ///
  /// Exporting is what ends up in front of the portal, so it stays shut until
  /// the operator has confirmed the two figures this tool could not source.
  List<String> get exportBlockReasons => <String>[
    if (establishmentName.trim().isEmpty || establishmentAddress.trim().isEmpty)
      'Fill in the establishment name and address in Settings.',
    if (!layoutCheckedAgainstPortal)
      'Confirm in Settings that you have compared this tool\'s working field '
          'layout ($formCLayoutVersion) with the current Form III on the '
          'portal.',
    if (!reportingWindowChecked)
      'Confirm in Settings that you have read the reporting rules: '
          '$arrivalReportHours hours after arrival, $departureReportHours '
          'hours after departure.',
  ];

  bool get exportsAllowed => exportBlockReasons.isEmpty;

  OperatorSettings copyWith({
    String? establishmentName,
    String? establishmentAddress,
    String? establishmentReference,
    String? establishmentPhone,
    int? reportingWindowHours,
    String? layoutCheckedVersion,
    bool? reportingWindowChecked,
  }) => OperatorSettings(
    establishmentName: establishmentName ?? this.establishmentName,
    establishmentAddress: establishmentAddress ?? this.establishmentAddress,
    establishmentReference:
        establishmentReference ?? this.establishmentReference,
    establishmentPhone: establishmentPhone ?? this.establishmentPhone,
    reportingWindowHours: reportingWindowHours ?? this.reportingWindowHours,
    layoutCheckedVersion: layoutCheckedVersion ?? this.layoutCheckedVersion,
    reportingWindowChecked:
        reportingWindowChecked ?? this.reportingWindowChecked,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'establishment_name': establishmentName,
    'establishment_address': establishmentAddress,
    'establishment_reference': establishmentReference,
    'establishment_phone': establishmentPhone,
    'reporting_window_hours': reportingWindowHours,
    'layout_checked_against_portal': layoutCheckedAgainstPortal,
    'layout_checked_version': layoutCheckedVersion,
    'reporting_window_checked': reportingWindowChecked,
  };

  factory OperatorSettings.fromJson(Map<String, Object?> json) =>
      OperatorSettings(
        establishmentName: (json['establishment_name'] as String?) ?? '',
        establishmentAddress: (json['establishment_address'] as String?) ?? '',
        establishmentReference:
            (json['establishment_reference'] as String?) ?? '',
        establishmentPhone: (json['establishment_phone'] as String?) ?? '',
        reportingWindowHours:
            (json['reporting_window_hours'] as num?)?.toInt() ??
            defaultReportingWindowHours,
        // A file written before the version was stored ticked layout v1.
        layoutCheckedVersion:
            (json['layout_checked_version'] as String?) ??
            ((json['layout_checked_against_portal'] as bool?) ?? false
                ? 'working-layout-v1'
                : ''),
        reportingWindowChecked:
            (json['reporting_window_checked'] as bool?) ?? false,
      );
}

enum WindowState {
  /// No arrival time was recorded, or it will not parse. Shown as a problem,
  /// never as time in hand.
  arrivalNotRecorded,

  /// The operator has confirmed they filed on the portal. No countdown.
  filingConfirmed,

  withinWindow,

  /// Less than a quarter of the configured window is left.
  nearingEnd,

  /// Past the configured window.
  pastWindow,
}

class WindowStatus {
  const WindowStatus({
    required this.state,
    required this.windowHours,
    this.regime = form3,
    this.remaining,
    this.dueAt,
  });

  final WindowState state;
  final int windowHours;

  /// The form this stay is reported on, by its arrival date.
  final ReportingRegime regime;

  /// Negative once the configured window has passed.
  final Duration? remaining;
  final DateTime? dueAt;

  /// Whose figure the window is: the law's, or the operator's.
  String get _whose => regime.statesWindow && windowHours == arrivalReportHours
      ? '${windowHours}h limit for ${regime.formName} (rule 17(5))'
      : regime.statesWindow
      ? '${windowHours}h target you set (the law allows ${arrivalReportHours}h)'
      : '${windowHours}h window you set for ${regime.formName}';

  /// Always says whose figure this is.
  String get headline => switch (state) {
    WindowState.arrivalNotRecorded =>
      'No arrival time recorded - this entry has no countdown, which is not '
          'the same as nothing being due.',
    WindowState.filingConfirmed =>
      'You recorded this ${regime.formName} as filed on the portal.',
    WindowState.withinWindow => '${spell(remaining!)} left of the $_whose',
    WindowState.nearingEnd => 'Only ${spell(remaining!)} left of the $_whose',
    WindowState.pastWindow => '${spell(-remaining!)} past the $_whose',
  };

  static String spell(Duration d) {
    if (d.inHours >= 1) {
      final int h = d.inHours;
      final int m = d.inMinutes.remainder(60);
      return m == 0 ? '${h}h' : '${h}h ${m}m';
    }
    return '${d.inMinutes}m';
  }
}

/// Time left to report [guest], against the window the operator configured.
WindowStatus reportingStatus(
  GuestView guest,
  OperatorSettings settings,
  DateTime now,
) {
  final DateTime? arrival = assertedArrival(guest.values);
  final ReportingRegime regime = regimeFor(arrival);
  final int hours = settings.windowHoursFor(regime);
  if (guest.filingConfirmed) {
    return WindowStatus(
      state: WindowState.filingConfirmed,
      windowHours: hours,
      regime: regime,
    );
  }
  if (arrival == null) {
    return WindowStatus(
      state: WindowState.arrivalNotRecorded,
      windowHours: hours,
      regime: regime,
    );
  }
  final DateTime dueAt = arrival.add(Duration(hours: hours));
  final Duration remaining = dueAt.difference(now);
  final WindowState state = remaining.inSeconds <= 0
      ? WindowState.pastWindow
      : remaining.inSeconds * 4 <= hours * 3600
      ? WindowState.nearingEnd
      : WindowState.withinWindow;
  return WindowStatus(
    state: state,
    windowHours: hours,
    regime: regime,
    remaining: remaining,
    dueAt: dueAt,
  );
}

enum DepartureState {
  /// No departure recorded: the guest is still staying, or nobody noted it.
  notRecorded,

  /// Left before 1 September 2025: no departure report rule is stated here.
  beforeRule,

  /// The operator confirmed sending the departure details.
  reported,

  withinWindow,
  nearingEnd,
  pastWindow,
}

class DepartureStatus {
  const DepartureStatus({required this.state, this.remaining, this.dueAt});

  final DepartureState state;
  final Duration? remaining;
  final DateTime? dueAt;

  bool get needsAction =>
      state == DepartureState.withinWindow ||
      state == DepartureState.nearingEnd ||
      state == DepartureState.pastWindow;

  String get headline => switch (state) {
    DepartureState.notRecorded =>
      'Departure not recorded. When the guest leaves, record it: the '
          'departure details are due within ${departureReportHours}h.',
    DepartureState.beforeRule =>
      'Left before 1 September 2025. This tool states no departure report '
          'rule for that date.',
    DepartureState.reported =>
      'You recorded the departure as reported on the portal.',
    DepartureState.withinWindow =>
      '${WindowStatus.spell(remaining!)} left of the ${departureReportHours}h '
          'limit to report the departure (rule 17(6))',
    DepartureState.nearingEnd =>
      'Only ${WindowStatus.spell(remaining!)} left of the '
          '${departureReportHours}h limit to report the departure (rule 17(6))',
    DepartureState.pastWindow =>
      '${WindowStatus.spell(-remaining!)} past the ${departureReportHours}h '
          'limit to report the departure (rule 17(6))',
  };
}

/// Time left to report [guest]'s departure, against rule 17(6).
DepartureStatus departureStatus(GuestView guest, DateTime now) {
  final DateTime? left = guest.departedAt;
  if (left == null) {
    return const DepartureStatus(state: DepartureState.notRecorded);
  }
  if (guest.departureReported) {
    return const DepartureStatus(state: DepartureState.reported);
  }
  if (!departureMustBeReported(left)) {
    return const DepartureStatus(state: DepartureState.beforeRule);
  }
  final DateTime dueAt = left.add(const Duration(hours: departureReportHours));
  final Duration remaining = dueAt.difference(now);
  final DepartureState state = remaining.inSeconds <= 0
      ? DepartureState.pastWindow
      : remaining.inSeconds * 4 <= departureReportHours * 3600
      ? DepartureState.nearingEnd
      : DepartureState.withinWindow;
  return DepartureStatus(state: state, remaining: remaining, dueAt: dueAt);
}
