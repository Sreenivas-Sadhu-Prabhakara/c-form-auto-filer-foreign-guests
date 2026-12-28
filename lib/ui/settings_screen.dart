import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../domain/form_c.dart';
import '../domain/law.dart';
import '../domain/settings.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// The establishment's own details, the operator's own reporting target,
/// and the two confirmations that open exporting.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _hours = TextEditingController();
  bool _layoutChecked = false;
  bool _windowChecked = false;
  bool _prefilled = false;
  String? _hoursProblem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final OperatorSettings s = RegisterScope.of(context).settings;
    _name.text = s.establishmentName;
    _address.text = s.establishmentAddress;
    _reference.text = s.establishmentReference;
    _phone.text = s.establishmentPhone;
    _hours.text = '${s.reportingWindowHours}';
    _layoutChecked = s.layoutCheckedAgainstPortal;
    _windowChecked = s.reportingWindowChecked;
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _reference.dispose();
    _phone.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final RegisterStore store = RegisterScope.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final int? hours = int.tryParse(_hours.text.trim());
    if (hours == null || hours < 1 || hours > arrivalReportHours) {
      setState(() {
        _hoursProblem =
            'Give a whole number of hours from 1 to $arrivalReportHours, the '
            'limit rule 17(5) sets.';
      });
      return;
    }
    setState(() => _hoursProblem = null);
    await store.updateSettings(
      store.settings.copyWith(
        establishmentName: _name.text.trim(),
        establishmentAddress: _address.text.trim(),
        establishmentReference: _reference.text.trim(),
        establishmentPhone: _phone.text.trim(),
        reportingWindowHours: hours,
        layoutCheckedVersion: _layoutChecked
            ? formCLayoutVersion
            : store.settings.layoutCheckedAgainstPortal
            ? ''
            : store.settings.layoutCheckedVersion,
        reportingWindowChecked: _windowChecked,
      ),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final RegisterStore store = RegisterScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: <Widget>[
          Text(
            'This establishment',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Name of hotel / homestay / guesthouse',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Address (the guest\'s address in India)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reference,
            decoration: const InputDecoration(
              labelText: 'Your establishment\'s reference on the portal',
              helperText: 'Optional. Whatever identifier the portal asks for.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone / mobile number of the place of stay',
              helperText: 'Optional. Form III asks for it.',
            ),
          ),

          const SizedBox(height: 26),
          Text(
            'Reporting window',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            reportingWindowCaveat,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.cautionInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _hours,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Your own target, hours from arrival',
              errorText: _hoursProblem,
              helperText:
                  'At most $arrivalReportHours, the law\'s limit. Set less to '
                  'be warned earlier.',
              helperMaxLines: 3,
            ),
          ),

          const SizedBox(height: 26),
          Text(
            'Before you export',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Exporting stays shut until both of these are ticked: the portal '
            'form may differ from the Gazette text this layout follows.',
          ),
          const SizedBox(height: 6),
          CheckboxListTile(
            value: _layoutChecked,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (bool? v) => setState(() => _layoutChecked = v ?? false),
            title: Text(
              'I have compared this tool\'s working field layout '
              '($formCLayoutVersion) with the current Form III on the portal.',
            ),
          ),
          CheckboxListTile(
            value: _windowChecked,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (bool? v) => setState(() => _windowChecked = v ?? false),
            title: const Text(
              'I have read the reporting rules: Form III within 24 hours of '
              'arrival, departure details within 24 hours of departure, OCI '
              'cardholders included.',
            ),
          ),

          const SizedBox(height: 26),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save settings'),
          ),

          const SizedBox(height: 30),
          Text(
            'Where the data is',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          NoticeCard(
            title: 'Passport data lives in one file on this device',
            tone: NoticeTone.neutral,
            lines: <String>[
              store.fileLocation,
              'Nobody but this app and whoever can use this device - or read '
                  'a device backup of it - can read that file. There is no '
                  'account, no server, no sync and no analytics, and the app '
                  'makes no network calls at all.',
              'Keep this device locked and keep its backups wherever your own '
                  'policy says passport copies belong.',
              retentionRule,
              'Retention: this tool deletes nothing by itself. Uninstalling '
                  'the app removes the file, so keep a backup of it for at '
                  'least a year after the last guest left before you do.',
            ],
          ),
          const SizedBox(height: 8),
          ChainCheckLine(check: store.register.verify()),
          const SizedBox(height: 8),
          Text(
            'The register is append-only: ${store.register.entries.length} '
            'entries, no edit path and no delete path. Each entry hashes the '
            'one before it (SHA-256), so a changed or removed entry is named '
            'by the check above.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
