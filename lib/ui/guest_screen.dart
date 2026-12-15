import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../domain/export.dart';
import '../domain/form_c.dart';
import '../domain/register.dart';
import '../domain/settings.dart';
import 'app_scope.dart';
import 'guest_form_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// One guest: the prepared Form C, its history, and the two things the
/// operator can do with it - export it, and record that they filed it.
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
                      'This Form C has been prepared in this app only. It has '
                          'not been sent anywhere. File it on the Bureau of '
                          'Immigration / FRRO portal, then record that here.',
                    status.headline,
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
                Text(
                  'Form C draft',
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
        '${exportFileName(kind: 'sheet', now: now, guestId: guest.guestId)}.txt',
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
      builder: (_) => _FiledDialog(guestId: guest.guestId),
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
}

/// Recording a filing is a statement the operator makes, so it asks for the
/// portal's own reference and an explicit tick. The app never ticks it.
class _FiledDialog extends StatefulWidget {
  const _FiledDialog({required this.guestId});

  final String guestId;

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
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'This app cannot file anything and cannot check whether anything '
            'was filed. Tick this only if you have already filed this Form C '
            'yourself on the Bureau of Immigration / FRRO portal.',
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
