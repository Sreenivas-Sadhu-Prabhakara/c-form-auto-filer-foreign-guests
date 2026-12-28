import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/register_store.dart';
import '../domain/form_c.dart';
import '../domain/law.dart';
import '../domain/mrz.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Preparing a Form III draft (Form C for an arrival before 1 September 2025): read the passport MRZ, then fill in what the MRZ
/// does not carry.
///
/// The same screen records a correction, which is appended as a new entry
/// superseding the old one - the register has no edit path.
class GuestFormScreen extends StatefulWidget {
  const GuestFormScreen({this.correcting, super.key});

  /// When set, this is a correction to that guest rather than a new guest.
  final GuestView? correcting;

  @override
  State<GuestFormScreen> createState() => _GuestFormScreenState();
}

class _GuestFormScreenState extends State<GuestFormScreen> {
  final TextEditingController _mrz = TextEditingController();
  final TextEditingController _correctionNote = TextEditingController();
  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{};
  final ScrollController _scroll = ScrollController();

  MrzRead? _read;

  /// Exactly what a successful MRZ read produced. The entry is only recorded
  /// as MRZ-verified if the saved values still match this.
  FormCValues _verifiedFromMrz = const <String, String>{};

  List<FormCProblem> _problems = const <FormCProblem>[];
  String? _ruleViolation;
  bool _saving = false;

  bool get _isCorrection => widget.correcting != null;

  @override
  void initState() {
    super.initState();
    for (final FormCField field in formCFields) {
      _fields[field.key] = TextEditingController();
    }
  }

  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final RegisterStore store = RegisterScope.of(context);
    final FormCValues start =
        widget.correcting?.values ?? store.settings.establishmentValues;
    for (final MapEntry<String, String> e in start.entries) {
      _fields[e.key]?.text = e.value;
    }
  }

  @override
  void dispose() {
    _mrz.dispose();
    _correctionNote.dispose();
    _scroll.dispose();
    for (final TextEditingController c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _readMrz() {
    final MrzRead read = readPassportMrz(_mrz.text, now: DateTime.now());
    setState(() {
      _read = read;
      if (read is MrzReadOk) {
        _verifiedFromMrz = formCValuesFromMrz(read.fields);
        for (final MapEntry<String, String> e in _verifiedFromMrz.entries) {
          _fields[e.key]?.text = e.value;
        }
      } else {
        // A failed read contributes nothing. Whatever is in the fields stays
        // as it was, and the entry can no longer claim to be MRZ-verified.
        _verifiedFromMrz = const <String, String>{};
      }
    });
  }

  FormCValues _currentValues() => <String, String>{
    for (final MapEntry<String, TextEditingController> e in _fields.entries)
      e.key: e.value.text.trim(),
  };

  /// MRZ-verified only while every field the read filled still holds exactly
  /// what the read produced.
  PassportDataSource _source(FormCValues values) {
    if (_verifiedFromMrz.isEmpty) return PassportDataSource.typedByOperator;
    for (final MapEntry<String, String> e in _verifiedFromMrz.entries) {
      if ((values[e.key] ?? '') != e.value) {
        return PassportDataSource.typedByOperator;
      }
    }
    return PassportDataSource.mrzVerified;
  }

  Future<void> _save() async {
    final RegisterStore store = RegisterScope.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final FormCValues values = _currentValues();
    final List<FormCProblem> problems = validateFormCValues(values);

    if (problems.isNotEmpty) {
      setState(() {
        _problems = problems;
        _ruleViolation = null;
      });
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    if (_isCorrection && _correctionNote.text.trim().isEmpty) {
      setState(() {
        _ruleViolation = 'A correction must say why it was made.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _problems = const <FormCProblem>[];
      _ruleViolation = null;
    });
    try {
      if (_isCorrection) {
        await store.correct(
          supersedesSeq: widget.correcting!.effectiveSeq,
          values: values,
          passportDataSource: _source(values),
          note: _correctionNote.text.trim(),
        );
      } else {
        await store.prepare(
          values: values,
          passportDataSource: _source(values),
        );
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Recorded in the register as PREPARED. Nothing has been sent to '
            'any portal.',
          ),
          duration: Duration(seconds: 6),
        ),
      );
      navigator.pop();
    } on RegisterRuleViolation catch (error) {
      setState(() {
        _saving = false;
        _ruleViolation = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isCorrection
              ? 'Correct ${widget.correcting!.guestId}'
              : 'Prepare a Form III',
        ),
      ),
      body: Column(
        children: <Widget>[
          const NotSubmittedBanner(full: notSubmittedWarning),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: <Widget>[
                if (_problems.isNotEmpty)
                  NoticeCard(
                    title: 'Not recorded: ${_problems.length} field(s) to fix',
                    tone: NoticeTone.alert,
                    lines: <String>[
                      for (final FormCProblem p in _problems)
                        '${p.label}: ${p.message}',
                    ],
                  ),
                if (_ruleViolation != null)
                  NoticeCard(
                    title: 'The register refused this entry',
                    tone: NoticeTone.alert,
                    lines: <String>[_ruleViolation!],
                  ),
                if (_isCorrection)
                  NoticeCard(
                    title: 'This is a correction, not an edit',
                    tone: NoticeTone.caution,
                    lines: <String>[
                      'The original entry ${widget.correcting!.effectiveSeq} '
                          'stays in the register for ever. This appends a new '
                          'entry that supersedes it, and says why.',
                    ],
                  ),
                _mrzSection(context),
                const SizedBox(height: 18),
                Text(
                  'Form III fields',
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
                const SizedBox(height: 4),
                Text(
                  '$whoIsCovered A guest who arrived before 1 September 2025 '
                  'is labelled Form C, from the arrival time below.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                for (final FormCField field in formCFields)
                  _field(context, field),
                if (_isCorrection) ...<Widget>[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _correctionNote,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Why is this being corrected?',
                      helperText: 'Kept with the correction, for ever.',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _isCorrection
                        ? 'Append the correction'
                        : 'Record as PREPARED',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mrzSection(BuildContext context) {
    final MrzRead? read = _read;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Passport machine-readable zone',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'The two lines of 44 characters printed at the bottom of the '
          'passport data page (ICAO 9303 TD3). Type or paste them. Every '
          'check digit in the zone is verified before any field is filled.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey<String>('mrz-input'),
          controller: _mrz,
          minLines: 2,
          maxLines: 3,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9<\n]')),
          ],
          decoration: const InputDecoration(
            labelText: 'MRZ lines',
            hintText: 'P<UTOERIKSSON<<ANNA<MARIA<<<...',
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _readMrz,
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Read the zone'),
        ),
        if (read is MrzReadFailed) ...<Widget>[
          const SizedBox(height: 12),
          NoticeCard(
            title: 'MRZ NOT READ - no passport data was taken from it',
            tone: NoticeTone.alert,
            lines: <String>[
              ...read.problems,
              'A zone whose check digits do not add up has been mis-typed, '
                  'mis-scanned or altered. Nothing from it has been put into '
                  'the fields below. Check the zone and read it again, or '
                  'type the details from the passport data page by hand - in '
                  'which case this entry is recorded as typed, not verified.',
            ],
          ),
        ],
        if (read is MrzReadOk) ...<Widget>[
          const SizedBox(height: 12),
          NoticeCard(
            title: 'Zone read: every ICAO 9303 check digit matches',
            tone: NoticeTone.confirmed,
            lines: <String>[
              for (final MrzCheckResult c in read.fields.checks) c.description,
              'Dates: the zone prints two-digit years and does not say which '
                  'century. Date of birth reads '
                  '${read.fields.birthDate.raw} and is taken as the most '
                  'recent past year; expiry reads '
                  '${read.fields.expiryDate.raw} and is taken as the year '
                  'nearest today. Check both against the data page.',
              'Spelling: MRZ transliteration drops apostrophes and turns '
                  'hyphens into spaces, so check the name against the '
                  'passport data page.',
            ],
          ),
        ],
      ],
    );
  }

  Widget _field(BuildContext context, FormCField field) {
    final TextEditingController controller = _fields[field.key]!;
    final bool required = field.requiredForDraft;
    final String label = required ? '${field.label} *' : field.label;

    final Map<String, String>? choices = field.choices;
    if (choices != null) {
      final String current = controller.text;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey<String>('field-${field.key}'),
          // Every item carries an explicit value; the placeholder is a hint,
          // not an item, so no label text can be submitted as a value.
          initialValue: choices.containsKey(current) ? current : null,
          decoration: InputDecoration(
            labelText: label,
            helperText: field.hint.isEmpty ? null : field.hint,
            helperMaxLines: 4,
          ),
          hint: const Text('Choose'),
          items: <DropdownMenuItem<String>>[
            for (final MapEntry<String, String> c in choices.entries)
              DropdownMenuItem<String>(value: c.key, child: Text(c.value)),
          ],
          onChanged: (String? value) {
            if (value == null) return;
            setState(() => controller.text = value);
          },
        ),
      );
    }

    final bool establishment = field.source == FormCSource.establishment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: ValueKey<String>('field-${field.key}'),
        controller: controller,
        readOnly: establishment && !_isCorrection,
        autocorrect: false,
        minLines: 1,
        maxLines: field.key == 'remarks' ? 3 : 1,
        decoration: InputDecoration(
          labelText: label,
          helperText: _helper(field, establishment),
          helperMaxLines: 5,
          suffixIcon: field.isDate
              ? IconButton(
                  tooltip: 'Pick a date',
                  icon: const Icon(Icons.event_outlined),
                  onPressed: () => _pickDate(controller),
                )
              : field.key == 'arrived_at_property_at'
              ? IconButton(
                  tooltip: 'Use the clock now',
                  icon: const Icon(Icons.schedule_outlined),
                  onPressed: () => setState(
                    () => controller.text = formatLocalDateTime(DateTime.now()),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  String _helper(FormCField field, bool establishment) {
    final List<String> parts = <String>[
      if (establishment && !_isCorrection) 'From Settings.',
      if (field.isDate) 'yyyy-MM-dd',
      if (field.key == 'arrived_at_property_at') 'yyyy-MM-ddTHH:mm',
      if (field.hint.isNotEmpty) field.hint,
    ];
    return parts.join(' ');
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: parseIsoDate(controller.text) ?? now,
      firstDate: DateTime(now.year - 120),
      lastDate: DateTime(now.year + 30),
    );
    if (picked != null) {
      setState(() => controller.text = formatIsoDate(picked));
    }
  }
}
