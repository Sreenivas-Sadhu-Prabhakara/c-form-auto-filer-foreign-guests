import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../domain/export.dart';
import '../domain/form_c.dart';
import '../domain/law.dart';
import '../domain/register.dart';
import '../domain/settings.dart';
import 'app_scope.dart';
import 'guest_form_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// One guest: the prepared report (Form III, or Form C for a stay before 1
/// September 2025), its history, and what the operator can do with it -
/// export it, record that they filed it, record the departure and that they
/// reported it.
class GuestScreen extends StatelessWidget {
  const GuestScreen({required this.guestId, super.key});

  final String guestId;

  @override
  Widget build(BuildContext context) {
    final RegisterStore store = RegisterScope.of(context);
    final GuestView? guest = store.register.guest(guestId);

    if (guest == null) {
      return Scaffold(
        appBar: AppBar(title: Text(guestId)),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: NoticeCard(
            title: 'Not in the register',
            tone: NoticeTone.alert,
            lines: <String>[
              'No guest "$guestId" could be found. Nothing has been deleted - '
                  'the register has no delete path - so this is a fault worth '
                  'reporting.',
            ],
          ),
        ),
      );
    }

    final OperatorSettings settings = store.settings;
    final WindowStatus status = reportingStatus(
      guest,
      settings,
      DateTime.now(),
    );
    final DepartureStatus departure = departureStatus(guest, DateTime.now());
    final String form = status.regime.formName;

    return Scaffold(
      appBar: AppBar(title: Text('${guest.guestId} - ${guest.displayName}')),
      body: Column(
        children: <Widget>[
          const NotSubmittedBanner(full: notSubmittedWarning),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: <Widget>[
                NoticeCard(
                  title: guest.filingConfirmed
                      ? 'You confirmed this was filed on the portal'
                      : 'PREPARED - not filed',
                  tone: guest.filingConfirmed
                      ? NoticeTone.confirmed
                      : NoticeTone.caution,
                  lines: <String>[
                    if (guest.filingConfirmed)
                      'Recorded at ${guest.filedAt!.toIso8601String()} (UTC) '
                          'with reference "${guest.filingReference}". That is '
                          'your statement; this app cannot check it.'
                    else
                      'This $form has been prepared in this app only. It has '
                          'not been sent anywhere. File it on the Bureau of '
                          'Immigration portal (indianfrro.gov.in), then record '
                          'that here.',
                    status.headline,
                    'Reported on $form under the ${status.regime.law}, '
                        'because the guest arrived '
                        '${status.regime.isForm3 ? 'on or after' : 'before'} '
                        '1 September 2025.',
                    reportingWindowCaveat,
                  ],
                ),
                NoticeCard(
                  title:
                      guest.passportDataSource == PassportDataSource.mrzVerified
                      ? 'Passport fields: read from the MRZ, all check digits '
                            'matched'
                      : 'Passport fields: typed, no MRZ check digits verified',
                  tone:
                      guest.passportDataSource == PassportDataSource.mrzVerified
                      ? NoticeTone.confirmed
                      : NoticeTone.caution,
                  lines: const <String>[],
                ),
                NoticeCard(
                  title: guest.departed
                      ? 'Departed ${formatLocalDateTime(guest.departedAt!)}'
                      : 'Departure not recorded',
                  tone: departure.state == DepartureState.pastWindow
                      ? NoticeTone.alert
                      : departure.needsAction ||
                            departure.state == DepartureState.notRecorded
                      ? NoticeTone.caution
                      : departure.state == DepartureState.reported
                      ? NoticeTone.confirmed
                      : NoticeTone.neutral,
                  lines: <String>[
                    departure.headline,
                    if (guest.departureReported)
                      'Recorded at '
                          '${guest.departureReportedAt!.toIso8601String()} '
                          '(UTC) with reference "${guest.departureReference}".',
                  ],
                ),
                Text(
                  '$form draft',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  layoutWarning,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.cautionInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                for (final FormCField field in formCFields)
                  FieldRow(
                    label: field.label,
                    value: guest.values[field.key] ?? '',
                  ),
                const SizedBox(height: 20),
                if (!settings.exportsAllowed)
                  NoticeCard(
                    title: 'Export is shut',
                    tone: NoticeTone.caution,
                    lines: settings.exportBlockReasons,
                  ),
                FilledButton.icon(
                  onPressed: settings.exportsAllowed
                      ? () => _exportSheet(context, store, guest)
                      : null,
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('Write this sheet to a file'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GuestFormScreen(correcting: guest),
                    ),
                  ),
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('Record a correction'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: guest.filingConfirmed
                      ? null
                      : () => _confirmFiled(context, store, guest),
                  icon: const Icon(Icons.assignment_turned_in_outlined),
                  label: Text(
                    guest.filingConfirmed
                        ? 'Already recorded as filed'
                        : 'I have filed this on the portal myself',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _recordDeparture(context, store, guest),
                  icon: const Icon(Icons.logout),
                  label: Text(
                    guest.departed
                        ? 'Correct the departure time'
                        : 'Record the departure',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: guest.departed && !guest.departureReported
                      ? () => _confirmDepartureReported(context, store, guest)
                      : null,
                  icon: const Icon(Icons.assignment_return_outlined),
                  label: Text(
                    guest.departureReported
                        ? 'Departure already recorded as reported'
                        : 'I have reported the departure on the portal',
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Register history',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final RegisterEntry entry in store.register.historyOf(
                  guest.guestId,
                ))
                  _HistoryTile(entry: entry),
                const SizedBox(height: 10),
                ChainCheckLine(check: store.register.verify()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportSheet(
    BuildContext context,
    RegisterStore store,
    GuestView guest,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final DateTime now = DateTime.now();
    final String contents = formCDraftSheet(
      guest: guest,
      settings: store.settings,
      chain: store.register.verify(),
      now: now,
    );
    try {
      final String path = await store.writeExport(
        '${exportFileName(kind: 'sheet', now: now, guestId: guest.guestId, regime: regimeFor(assertedArrival(guest.values)))}.txt',
        contents,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('Written to $path. Nothing was sent anywhere.'),
          duration: const Duration(seconds: 8),
        ),
      );
    } on Object catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('The sheet could not be written: $error')),
      );
    }
  }

  Future<void> _confirmFiled(
    BuildContext context,
    RegisterStore store,
    GuestView guest,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? reference = await showDialog<String>(
      context: context,
      builder: (_) => _FiledDialog(
        what: 'this ${regimeFor(assertedArrival(guest.values)).formName}',
      ),
    );
    if (reference == null) return;
    try {
      await store.confirmFiledOnPortal(
        guestId: guest.guestId,
        filingReference: reference,
      );
    } on RegisterRuleViolation catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _recordDeparture(
    BuildContext context,
    RegisterStore store,
    GuestView guest,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final (DateTime, String)? answer = await showDialog<(DateTime, String)>(
      context: context,
      builder: (_) => _DepartureDialog(correcting: guest.departed),
    );
    if (answer == null) return;
    try {
      await store.recordDeparture(
        guestId: guest.guestId,
        departedAt: answer.$1,
        note: answer.$2,
      );
    } on RegisterRuleViolation catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _confirmDepartureReported(
    BuildContext context,
    RegisterStore store,
    GuestView guest,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? reference = await showDialog<String>(
      context: context,
      builder: (_) => const _FiledDialog(what: 'the departure details'),
    );
    if (reference == null) return;
    try {
      await store.confirmDepartureReported(
        guestId: guest.guestId,
        filingReference: reference,
      );
    } on RegisterRuleViolation catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

/// Asks when the guest left. "Now" is taken when the dialog opens, and the
/// operator can type an earlier time.
class _DepartureDialog extends StatefulWidget {
  const _DepartureDialog({required this.correcting});

  final bool correcting;

  @override
  State<_DepartureDialog> createState() => _DepartureDialogState();
}

class _DepartureDialogState extends State<_DepartureDialog> {
  late final TextEditingController _when = TextEditingController(
    text: formatLocalDateTime(DateTime.now()),
  );
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _when.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DateTime? when = parseLocalDateTime(_when.text.trim());
    final bool ready =
        when != null && (!widget.correcting || _note.text.trim().isNotEmpty);
    return AlertDialog(
      title: Text(
        widget.correcting ? 'Correct the departure' : 'Record the departure',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'The departure details are due on the portal within '
              '$departureReportHours hours of the guest leaving (rule 17(6)). '
              'Recording it here sends nothing.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _when,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Date and time the guest left',
                helperText: 'yyyy-MM-ddTHH:mm, local time',
                errorText: when == null ? 'Not a real date and time' : null,
              ),
            ),
            if (widget.correcting)
              TextField(
                controller: _note,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Why this replaces the time recorded',
                  helperText: 'Required. Both stay in the register.',
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready
              ? () => Navigator.of(context).pop((when, _note.text.trim()))
              : null,
          child: const Text('Record it'),
        ),
      ],
    );
  }
}

/// Recording a filing is a statement the operator makes, so it asks for the
/// portal's own reference and an explicit tick. The app never ticks it.
class _FiledDialog extends StatefulWidget {
  const _FiledDialog({required this.what});

  /// What was filed, as a phrase: "this Form III", "the departure details".
  final String what;

  @override
  State<_FiledDialog> createState() => _FiledDialogState();
}

class _FiledDialogState extends State<_FiledDialog> {
  final TextEditingController _reference = TextEditingController();
  bool _ticked = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _ticked && _reference.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Record this as filed'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'This app cannot file anything and cannot check whether anything '
              'was filed. Tick this only if you have already filed '
              '${widget.what} yourself on the Bureau of Immigration portal.',
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _ticked,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (bool? v) => setState(() => _ticked = v ?? false),
              title: const Text('I filed it myself on the portal'),
            ),
            TextField(
              controller: _reference,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Portal acknowledgement / reference',
                helperText: 'What the portal gave you back. Required.',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready
              ? () => Navigator.of(context).pop(_reference.text.trim())
              : null,
          child: const Text('Record it'),
        ),
      ],
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});

  final RegisterEntry entry;

  @override
  Widget build(BuildContext context) {
    final String kind = switch (entry.kind) {
      RegisterEntryKind.prepared => 'PREPARED',
      RegisterEntryKind.correction =>
        'CORRECTION, supersedes entry ${entry.supersedes}',
      RegisterEntryKind.filingConfirmedByOperator =>
        'FILING CONFIRMED BY THE OPERATOR',
      RegisterEntryKind.departed =>
        'DEPARTED ${entry.values[departedAtKey] ?? ''}'
            '${entry.supersedes == null ? '' : ', supersedes entry ${entry.supersedes}'}',
      RegisterEntryKind.departureReportedByOperator =>
        'DEPARTURE REPORT CONFIRMED BY THE OPERATOR',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Entry ${entry.seq}: $kind',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Recorded from the clock: ${entry.recordedAt.toIso8601String()}',
          ),
          if (entry.note.isNotEmpty) Text('Reason: ${entry.note}'),
          if (entry.filingReference.isNotEmpty)
            Text('Portal reference: ${entry.filingReference}'),
          Text(
            'Hash (${entry.version}): ${entry.hash.substring(0, 16)}...',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
