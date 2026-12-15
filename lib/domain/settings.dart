/// What the operator configures, and the one piece of arithmetic that follows
/// from it: how long is left to report an arrival.
///
/// The reporting window is **a number the operator sets**, not a rule this
/// tool asserts. The Registration of Foreigners Act, 1939 and the Bureau of
/// Immigration / FRRO do set a reporting requirement for hotel keepers, but
/// its current computation - the clock it runs from, which guest categories it
/// covers, what happens if it is missed - was not sourced for this tool, so
/// none of that is encoded here. The app counts down against whatever figure
/// is in [OperatorSettings.reportingWindowHours] and says so on screen.
library;

import 'form_c.dart';
import 'register.dart';

/// Shown next to the window figure everywhere it appears.
const String reportingWindowCaveat =
    'Check current rules. The reporting window below is a figure you set, not '
    'a rule this tool knows. This tool states no deadline, no penalty and no '
    'exemption, and it counts down only against your figure. Confirm the '
    'current requirement with the Bureau of Immigration / FRRO.';

/// The starting figure, chosen only so the field is not blank. It is not a
/// statement of the rule.
const int defaultReportingWindowHours = 24;

class OperatorSettings {
  const OperatorSettings({
    this.establishmentName = '',
    this.establishmentAddress = '',
    this.establishmentReference = '',
    this.reportingWindowHours = defaultReportingWindowHours,
    this.layoutCheckedAgainstPortal = false,
    this.reportingWindowChecked = false,
  });

  final String establishmentName;
  final String establishmentAddress;
  final String establishmentReference;

  /// Hours from the asserted arrival within which the operator intends to
  /// report. Their figure, labelled as theirs.
  final int reportingWindowHours;

  /// The operator states they have compared this tool's working layout with
  /// the current portal form.
  final bool layoutCheckedAgainstPortal;

  /// The operator states they have confirmed the current reporting window.
  final bool reportingWindowChecked;

  /// The establishment fields of the Form C working layout.
  FormCValues get establishmentValues => <String, String>{
    'establishment_name': establishmentName,
    'establishment_address': establishmentAddress,
    'establishment_reference': establishmentReference,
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
          'layout ($formCLayoutVersion) with the current Form C on the FRRO '
          'portal.',
    if (!reportingWindowChecked)
      'Confirm in Settings that you have checked the current reporting window '
          'with the Bureau of Immigration / FRRO.',
  ];

  bool get exportsAllowed => exportBlockReasons.isEmpty;

  OperatorSettings copyWith({
    String? establishmentName,
    String? establishmentAddress,
    String? establishmentReference,
    int? reportingWindowHours,
    bool? layoutCheckedAgainstPortal,
    bool? reportingWindowChecked,
  }) => OperatorSettings(
    establishmentName: establishmentName ?? this.establishmentName,
    establishmentAddress: establishmentAddress ?? this.establishmentAddress,
    establishmentReference:
        establishmentReference ?? this.establishmentReference,
    reportingWindowHours: reportingWindowHours ?? this.reportingWindowHours,
    layoutCheckedAgainstPortal:
        layoutCheckedAgainstPortal ?? this.layoutCheckedAgainstPortal,
    reportingWindowChecked:
        reportingWindowChecked ?? this.reportingWindowChecked,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'establishment_name': establishmentName,
    'establishment_address': establishmentAddress,
    'establishment_reference': establishmentReference,
    'reporting_window_hours': reportingWindowHours,
    'layout_checked_against_portal': layoutCheckedAgainstPortal,
    'reporting_window_checked': reportingWindowChecked,
  };

  factory OperatorSettings.fromJson(Map<String, Object?> json) =>
      OperatorSettings(
        establishmentName: (json['establishment_name'] as String?) ?? '',
        establishmentAddress: (json['establishment_address'] as String?) ?? '',
        establishmentReference:
            (json['establishment_reference'] as String?) ?? '',
        reportingWindowHours:
            (json['reporting_window_hours'] as num?)?.toInt() ??
            defaultReportingWindowHours,
        layoutCheckedAgainstPortal:
            (json['layout_checked_against_portal'] as bool?) ?? false,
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
    this.remaining,
    this.dueAt,
  });

  final WindowState state;
  final int windowHours;

  /// Negative once the configured window has passed.
  final Duration? remaining;
  final DateTime? dueAt;

  /// Always says whose figure this is.
  String get headline => switch (state) {
    WindowState.arrivalNotRecorded =>
      'No arrival time recorded - this entry has no countdown, which is not '
          'the same as nothing being due.',
    WindowState.filingConfirmed => 'You recorded this as filed on the portal.',
    WindowState.withinWindow =>
      '${_spell(remaining!)} left of the ${windowHours}h window you set',
    WindowState.nearingEnd =>
      'Only ${_spell(remaining!)} left of the ${windowHours}h window you set',
    WindowState.pastWindow =>
      '${_spell(-remaining!)} past the ${windowHours}h window you set',
  };

  static String _spell(Duration d) {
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
  final int hours = settings.reportingWindowHours;
  if (guest.filingConfirmed) {
    return WindowStatus(state: WindowState.filingConfirmed, windowHours: hours);
  }
  final DateTime? arrival = assertedArrival(guest.values);
  if (arrival == null) {
    return WindowStatus(
      state: WindowState.arrivalNotRecorded,
      windowHours: hours,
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
    remaining: remaining,
    dueAt: dueAt,
  );
}
