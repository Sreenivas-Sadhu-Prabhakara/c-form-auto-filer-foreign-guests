/// The foreigner register: an append-only, hash-chained list of entries.
///
/// This is a legally significant record of who stayed, so it behaves like the
/// bound paper register it replaces:
///
/// * **Append-only.** There is no edit and no delete. A mistake is corrected
///   by appending a [RegisterEntryKind.correction] that names the entry it
///   supersedes; both stay visible for ever.
/// * **No back-dating.** [RegisterEntry.recordedAt] comes from the clock when
///   the entry is appended and must not move backwards. The arrival the guest
///   asserts is a separate, separately-labelled field of the report values.
/// * **Tamper-evident.** Each entry hashes the previous entry's hash together
///   with its own canonical form (SHA-256). [ForeignerRegister.verify] re-walks
///   the chain and names the index where it first breaks.
///
/// The derived views - who is in the register, what their current details are,
/// whether the operator has confirmed filing - are computed by replaying the
/// entries. Nothing about them is stored.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'form_c.dart';

/// The canonical form the hash is taken over.
///
/// Tagged, and kept beside every entry, so that adding a field to the entry
/// later does not make existing chains verify as broken: old entries keep
/// hashing under the version they were written with. The departure kinds
/// added for Form III use the same canonical form (only their kind name is
/// new), so the tag is unchanged and every saved register still verifies.
const String registerEntryVersion = 'cform-register-entry-v1';

/// The key a [RegisterEntryKind.departed] entry stores its time under.
const String departedAtKey = 'departed_at';

enum RegisterEntryKind {
  /// A report draft (Form III, or Form C before 1 September 2025) prepared for a guest. Prepared is **not** filed.
  prepared,

  /// Corrected details, superseding an earlier entry for the same guest.
  correction,

  /// The operator states that they filed this guest's arrival report (Form
  /// III, or Form C before 1 September 2025) on the portal themselves. The app
  /// can never write this by itself: it has no way to know.
  filingConfirmedByOperator,

  /// The guest left, at the date and time in `values[departedAtKey]`. A later
  /// one for the same guest supersedes it and must say why.
  departed,

  /// The operator states that they sent the departure details on the portal
  /// (rule 17(6)). Like a filing confirmation, only the operator writes it.
  departureReportedByOperator,
}

String _kindName(RegisterEntryKind k) => switch (k) {
  RegisterEntryKind.prepared => 'prepared',
  RegisterEntryKind.correction => 'correction',
  RegisterEntryKind.filingConfirmedByOperator => 'filing_confirmed_by_operator',
  RegisterEntryKind.departed => 'departed',
  RegisterEntryKind.departureReportedByOperator =>
    'departure_reported_by_operator',
};

RegisterEntryKind? _kindFrom(String name) => switch (name) {
  'prepared' => RegisterEntryKind.prepared,
  'correction' => RegisterEntryKind.correction,
  'filing_confirmed_by_operator' => RegisterEntryKind.filingConfirmedByOperator,
  'departed' => RegisterEntryKind.departed,
  'departure_reported_by_operator' =>
    RegisterEntryKind.departureReportedByOperator,
  _ => null,
};

/// Whether the passport fields of an entry came from a check-digit-verified
/// MRZ read or were typed. Stored, shown and exported, because it is the
/// difference between a confirmed read and somebody's typing.
enum PassportDataSource { mrzVerified, typedByOperator }

String _sourceName(PassportDataSource s) => switch (s) {
  PassportDataSource.mrzVerified => 'mrz_verified',
  PassportDataSource.typedByOperator => 'typed_by_operator',
};

PassportDataSource _sourceFrom(String name) => name == 'mrz_verified'
    ? PassportDataSource.mrzVerified
    : PassportDataSource.typedByOperator;

/// Backslash-escapes the characters that separate fields in the canonical
/// form, so no value can imitate a field boundary.
String _escape(String value) => value
    .replaceAll('\\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\u0000', r'\0');

/// One immutable line of the register.
class RegisterEntry {
  const RegisterEntry({
    required this.seq,
    required this.recordedAt,
    required this.kind,
    required this.guestId,
    required this.values,
    required this.passportDataSource,
    required this.prevHash,
    required this.hash,
    this.supersedes,
    this.note = '',
    this.filingReference = '',
    this.version = registerEntryVersion,
  });

  /// Position in the chain, from 0, contiguous.
  final int seq;

  /// Taken from the clock when the entry was appended, in UTC. Never the
  /// arrival the guest asserts - that lives in `values`.
  final DateTime recordedAt;

  final RegisterEntryKind kind;

  /// Stable across corrections, so a guest's history can be followed.
  final String guestId;

  /// Working-layout values. Empty for a filing confirmation; only
  /// [departedAtKey] for a departure.
  final FormCValues values;

  final PassportDataSource passportDataSource;

  /// The seq this entry supersedes, for a correction.
  final int? supersedes;

  /// Why the correction was made, or any note on the filing.
  final String note;

  /// The acknowledgement the operator got back from the portal, typed by
  /// them. The app never produces one.
  final String filingReference;

  /// Hash of the previous entry, or the empty string for the first.
  final String prevHash;

  /// SHA-256 of [canonicalForm], hex.
  final String hash;

  /// Which canonical form [hash] was taken over.
  final String version;

  /// The exact bytes the hash covers. Injective: every field is escaped and
  /// the version is the first line.
  String get canonicalForm {
    if (version != registerEntryVersion) {
      throw StateError('No canonical form known for version "$version".');
    }
    final List<String> sortedKeys = values.keys.toList()..sort();
    return <String>[
      registerEntryVersion,
      '$seq',
      recordedAt.toUtc().toIso8601String(),
      _kindName(kind),
      _escape(guestId),
      supersedes?.toString() ?? '',
      _sourceName(passportDataSource),
      _escape(note),
      _escape(filingReference),
      for (final String k in sortedKeys) '$k=${_escape(values[k]!)}',
      prevHash,
    ].join('\n');
  }

  String computeHash() => sha256.convert(utf8.encode(canonicalForm)).toString();

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'seq': seq,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'kind': _kindName(kind),
    'guest_id': guestId,
    'supersedes': supersedes,
    'passport_data_source': _sourceName(passportDataSource),
    'note': note,
    'filing_reference': filingReference,
    'values': values,
    'prev_hash': prevHash,
    'hash': hash,
  };

  /// Throws [FormatException] on anything it cannot read. A register file that
  /// will not parse must stop the app loudly, never load as "empty".
  factory RegisterEntry.fromJson(Map<String, Object?> json) {
    Object? need(String key) {
      if (!json.containsKey(key)) {
        throw FormatException('Register entry is missing "$key".');
      }
      return json[key];
    }

    final RegisterEntryKind? kind = _kindFrom(need('kind') as String);
    if (kind == null) {
      throw FormatException('Unknown register entry kind "${json['kind']}".');
    }
    final DateTime? recordedAt = DateTime.tryParse(
      need('recorded_at') as String,
    );
    if (recordedAt == null) {
      throw FormatException('Register entry has an unreadable recorded_at.');
    }
    final Map<String, String> values = <String, String>{
      for (final MapEntry<Object?, Object?> e
          in (need('values') as Map<Object?, Object?>).entries)
        e.key.toString(): e.value.toString(),
    };
    return RegisterEntry(
      version: (json['version'] as String?) ?? registerEntryVersion,
      seq: (need('seq') as num).toInt(),
      recordedAt: recordedAt,
      kind: kind,
      guestId: need('guest_id') as String,
      supersedes: (json['supersedes'] as num?)?.toInt(),
      passportDataSource: _sourceFrom(
        (json['passport_data_source'] as String?) ?? '',
      ),
      note: (json['note'] as String?) ?? '',
      filingReference: (json['filing_reference'] as String?) ?? '',
      values: values,
      prevHash: (json['prev_hash'] as String?) ?? '',
      hash: need('hash') as String,
    );
  }
}

/// The result of re-walking the chain.
class ChainCheck {
  const ChainCheck.intact(this.entryCount) : brokenAtSeq = null, reason = '';

  const ChainCheck.broken({
    required this.brokenAtSeq,
    required this.reason,
    required this.entryCount,
  });

  final int? brokenAtSeq;
  final String reason;
  final int entryCount;

  bool get ok => brokenAtSeq == null;

  String get summary => ok
      ? 'Chain intact: $entryCount entries, every hash recomputed.'
      : 'Chain breaks at entry $brokenAtSeq of $entryCount: $reason';
}

/// A guest as the register currently reads, derived by replay.
class GuestView {
  const GuestView({
    required this.guestId,
    required this.preparedSeq,
    required this.effectiveSeq,
    required this.entryHash,
    required this.preparedAt,
    required this.values,
    required this.passportDataSource,
    required this.correctionSeqs,
    required this.filedAt,
    required this.filingReference,
    this.departedAt,
    this.departedSeq,
    this.departureReportedAt,
    this.departureReference = '',
  });

  final String guestId;

  /// The original entry for this guest.
  final int preparedSeq;

  /// The entry whose values are in force now.
  final int effectiveSeq;

  /// The hash of that entry, so an export can point at the chained line it
  /// came from.
  final String entryHash;

  /// When the original entry was recorded, from the clock.
  final DateTime preparedAt;

  final FormCValues values;
  final PassportDataSource passportDataSource;
  final List<int> correctionSeqs;

  /// When the **operator confirmed** they filed on the portal. Null means not
  /// confirmed - which is not the same as not filed, and is never shown as
  /// "filed".
  final DateTime? filedAt;

  final String filingReference;

  /// When the guest left, as the operator recorded it. Null: still staying,
  /// or the departure was not recorded.
  final DateTime? departedAt;

  /// The departure entry in force, so a correction can supersede it.
  final int? departedSeq;

  /// When the operator confirmed sending the departure details.
  final DateTime? departureReportedAt;
  final String departureReference;

  bool get filingConfirmed => filedAt != null;
  bool get departed => departedAt != null;
  bool get departureReported => departureReportedAt != null;
  bool get corrected => correctionSeqs.isNotEmpty;

  /// Values safe to put in a list on a shared screen.
  FormCValues get maskedValues => maskSensitive(values);

  String get displayName {
    final String surname = values['surname'] ?? '';
    final String given = values['given_names'] ?? '';
    if (surname.isEmpty && given.isEmpty) return '(no name recorded)';
    return given.isEmpty ? surname : '$surname, $given';
  }
}

/// Raised when an append would break one of the register's rules.
class RegisterRuleViolation implements Exception {
  RegisterRuleViolation(this.message);
  final String message;
  @override
  String toString() => 'RegisterRuleViolation: $message';
}

/// An immutable register. Every mutation returns a new one.
class ForeignerRegister {
  ForeignerRegister(List<RegisterEntry> entries)
    : entries = List<RegisterEntry>.unmodifiable(entries);

  ForeignerRegister.empty() : entries = const <RegisterEntry>[];

  final List<RegisterEntry> entries;

  bool get isEmpty => entries.isEmpty;

  String get _tipHash => entries.isEmpty ? '' : entries.last.hash;

  /// The guest id a fresh [prepare] would use, derived from the entry count so
  /// it needs no random source.
  String get _nextGuestId {
    int highest = 0;
    for (final RegisterEntry e in entries) {
      if (e.kind != RegisterEntryKind.prepared) continue;
      final int? n = int.tryParse(e.guestId.replaceFirst('G', ''));
      if (n != null && n > highest) highest = n;
    }
    return 'G${highest + 1}';
  }

  RegisterEntry _seal({
    required RegisterEntryKind kind,
    required String guestId,
    required DateTime recordedAt,
    required FormCValues values,
    required PassportDataSource passportDataSource,
    int? supersedes,
    String note = '',
    String filingReference = '',
  }) {
    if (entries.isNotEmpty && recordedAt.isBefore(entries.last.recordedAt)) {
      throw RegisterRuleViolation(
        'The register does not accept back-dated entries: the clock reads '
        'earlier than the last entry already in it.',
      );
    }
    final RegisterEntry draft = RegisterEntry(
      seq: entries.length,
      recordedAt: recordedAt.toUtc(),
      kind: kind,
      guestId: guestId,
      values: Map<String, String>.unmodifiable(values),
      passportDataSource: passportDataSource,
      supersedes: supersedes,
      note: note,
      filingReference: filingReference,
      prevHash: _tipHash,
      hash: '',
    );
    return RegisterEntry(
      seq: draft.seq,
      recordedAt: draft.recordedAt,
      kind: draft.kind,
      guestId: draft.guestId,
      values: draft.values,
      passportDataSource: draft.passportDataSource,
      supersedes: draft.supersedes,
      note: draft.note,
      filingReference: draft.filingReference,
      prevHash: draft.prevHash,
      hash: draft.computeHash(),
    );
  }

  /// Appends a prepared report draft for a new guest.
  ///
  /// Throws [RegisterRuleViolation] when the draft does not satisfy the
  /// working layout, so a bad draft never reaches the chain.
  (ForeignerRegister, RegisterEntry) prepare({
    required FormCValues values,
    required PassportDataSource passportDataSource,
    required DateTime recordedAt,
  }) {
    final List<FormCProblem> problems = validateFormCValues(values);
    if (problems.isNotEmpty) {
      throw RegisterRuleViolation(
        'The report draft is not complete: '
        '${problems.map((FormCProblem p) => '${p.label}: ${p.message}').join(' ')}',
      );
    }
    final RegisterEntry entry = _seal(
      kind: RegisterEntryKind.prepared,
      guestId: _nextGuestId,
      recordedAt: recordedAt,
      values: values,
      passportDataSource: passportDataSource,
    );
    return (ForeignerRegister(<RegisterEntry>[...entries, entry]), entry);
  }

  /// Appends a correction that supersedes [supersedesSeq] for the same guest.
  (ForeignerRegister, RegisterEntry) correct({
    required int supersedesSeq,
    required FormCValues values,
    required PassportDataSource passportDataSource,
    required DateTime recordedAt,
    required String note,
  }) {
    if (supersedesSeq < 0 || supersedesSeq >= entries.length) {
      throw RegisterRuleViolation(
        'Entry $supersedesSeq is not in the register, so nothing can '
        'supersede it.',
      );
    }
    final RegisterEntry target = entries[supersedesSeq];
    if (target.kind != RegisterEntryKind.prepared &&
        target.kind != RegisterEntryKind.correction) {
      throw RegisterRuleViolation(
        'Only a guest\'s details can be corrected here. A filing or a '
        'departure is corrected by recording it again.',
      );
    }
    if (note.trim().isEmpty) {
      throw RegisterRuleViolation('A correction must say why it was made.');
    }
    final List<FormCProblem> problems = validateFormCValues(values);
    if (problems.isNotEmpty) {
      throw RegisterRuleViolation(
        'Corrected draft is not complete: '
        '${problems.map((FormCProblem p) => '${p.label}: ${p.message}').join(' ')}',
      );
    }
    final RegisterEntry entry = _seal(
      kind: RegisterEntryKind.correction,
      guestId: target.guestId,
      recordedAt: recordedAt,
      values: values,
      passportDataSource: passportDataSource,
      supersedes: supersedesSeq,
      note: note,
    );
    return (ForeignerRegister(<RegisterEntry>[...entries, entry]), entry);
  }

  /// Records that the **operator** filed this guest's arrival report on the portal.
  ///
  /// Nothing in this app can discover that a form was filed, so nothing in
  /// this app calls it except an explicit confirmation by the operator.
  (ForeignerRegister, RegisterEntry) confirmFiledOnPortal({
    required String guestId,
    required DateTime recordedAt,
    required String filingReference,
    String note = '',
  }) {
    final bool known = entries.any(
      (RegisterEntry e) =>
          e.guestId == guestId && e.kind == RegisterEntryKind.prepared,
    );
    if (!known) {
      throw RegisterRuleViolation('No guest "$guestId" in the register.');
    }
    if (filingReference.trim().isEmpty) {
      throw RegisterRuleViolation(
        'Type the acknowledgement or reference the portal gave you, so the '
        'register records evidence and not just a tick.',
      );
    }
    final RegisterEntry entry = _seal(
      kind: RegisterEntryKind.filingConfirmedByOperator,
      guestId: guestId,
      recordedAt: recordedAt,
      values: const <String, String>{},
      passportDataSource: PassportDataSource.typedByOperator,
      filingReference: filingReference,
      note: note,
    );
    return (ForeignerRegister(<RegisterEntry>[...entries, entry]), entry);
  }

  /// Records that the guest left at [departedAt] (local time, as asserted).
  ///
  /// It cannot be before the recorded arrival or later than the clock. A
  /// second departure for the same guest supersedes the first and needs a
  /// [note] saying why.
  (ForeignerRegister, RegisterEntry) recordDeparture({
    required String guestId,
    required DateTime departedAt,
    required DateTime recordedAt,
    String note = '',
  }) {
    final GuestView? g = guest(guestId);
    if (g == null) {
      throw RegisterRuleViolation('No guest "$guestId" in the register.');
    }
    final DateTime? arrival = assertedArrival(g.values);
    if (arrival != null && departedAt.isBefore(arrival)) {
      throw RegisterRuleViolation(
        'The departure is before the recorded arrival '
        '(${formatLocalDateTime(arrival)}). Check both times.',
      );
    }
    if (departedAt.isAfter(recordedAt.toLocal())) {
      throw RegisterRuleViolation(
        'The departure is later than now. Record it when the guest has left.',
      );
    }
    if (g.departed && note.trim().isEmpty) {
      throw RegisterRuleViolation(
        'A departure is already recorded. Say why this one replaces it.',
      );
    }
    final RegisterEntry entry = _seal(
      kind: RegisterEntryKind.departed,
      guestId: guestId,
      recordedAt: recordedAt,
      values: <String, String>{departedAtKey: formatLocalDateTime(departedAt)},
      passportDataSource: PassportDataSource.typedByOperator,
      supersedes: g.departedSeq,
      note: note,
    );
    return (ForeignerRegister(<RegisterEntry>[...entries, entry]), entry);
  }

  /// Records that the **operator** sent this guest's departure details on the
  /// portal. Needs a recorded departure and the portal's reference.
  (ForeignerRegister, RegisterEntry) confirmDepartureReported({
    required String guestId,
    required DateTime recordedAt,
    required String filingReference,
    String note = '',
  }) {
    final GuestView? g = guest(guestId);
    if (g == null) {
      throw RegisterRuleViolation('No guest "$guestId" in the register.');
    }
    if (!g.departed) {
      throw RegisterRuleViolation(
        'Record the departure first: there is nothing to have reported yet.',
      );
    }
    if (filingReference.trim().isEmpty) {
      throw RegisterRuleViolation(
        'Type the acknowledgement or reference the portal gave you, so the '
        'register records evidence and not just a tick.',
      );
    }
    final RegisterEntry entry = _seal(
      kind: RegisterEntryKind.departureReportedByOperator,
      guestId: guestId,
      recordedAt: recordedAt,
      values: const <String, String>{},
      passportDataSource: PassportDataSource.typedByOperator,
      filingReference: filingReference,
      note: note,
    );
    return (ForeignerRegister(<RegisterEntry>[...entries, entry]), entry);
  }

  /// Re-walks the chain, recomputing every hash.
  ChainCheck verify() {
    String previous = '';
    for (int i = 0; i < entries.length; i++) {
      final RegisterEntry e = entries[i];
      if (e.seq != i) {
        return ChainCheck.broken(
          brokenAtSeq: i,
          reason: 'entry is numbered ${e.seq} but sits at position $i.',
          entryCount: entries.length,
        );
      }
      if (e.version != registerEntryVersion) {
        return ChainCheck.broken(
          brokenAtSeq: i,
          reason:
              'entry was written in canonical form "${e.version}", which this '
              'build cannot recompute. It was probably written by a newer '
              'version of this tool - do not treat it as tampered with.',
          entryCount: entries.length,
        );
      }
      if (e.prevHash != previous) {
        return ChainCheck.broken(
          brokenAtSeq: i,
          reason:
              'it records a different previous hash from the entry before it; '
              'an entry has been removed, reordered or replaced.',
          entryCount: entries.length,
        );
      }
      final String recomputed = e.computeHash();
      if (recomputed != e.hash) {
        return ChainCheck.broken(
          brokenAtSeq: i,
          reason: 'its contents no longer hash to the hash stored with it.',
          entryCount: entries.length,
        );
      }
      previous = e.hash;
    }
    return ChainCheck.intact(entries.length);
  }

  /// The register as it currently reads, newest guest first.
  List<GuestView> guests() {
    final Map<String, _Building> building = <String, _Building>{};
    final List<String> order = <String>[];

    for (final RegisterEntry e in entries) {
      switch (e.kind) {
        case RegisterEntryKind.prepared:
          building[e.guestId] = _Building(e);
          order.add(e.guestId);
        case RegisterEntryKind.correction:
          building[e.guestId]?.applyCorrection(e);
        case RegisterEntryKind.filingConfirmedByOperator:
          building[e.guestId]?.applyFiling(e);
        case RegisterEntryKind.departed:
          building[e.guestId]?.applyDeparture(e);
        case RegisterEntryKind.departureReportedByOperator:
          building[e.guestId]?.applyDepartureReported(e);
      }
    }

    return <GuestView>[
      for (final String id in order.reversed)
        if (building[id] != null) building[id]!.build(),
    ];
  }

  GuestView? guest(String guestId) {
    for (final GuestView g in guests()) {
      if (g.guestId == guestId) return g;
    }
    return null;
  }

  List<RegisterEntry> historyOf(String guestId) => <RegisterEntry>[
    for (final RegisterEntry e in entries)
      if (e.guestId == guestId) e,
  ];

  List<Map<String, Object?>> toJson() => <Map<String, Object?>>[
    for (final RegisterEntry e in entries) e.toJson(),
  ];

  factory ForeignerRegister.fromJson(List<Object?> json) =>
      ForeignerRegister(<RegisterEntry>[
        for (final Object? e in json)
          RegisterEntry.fromJson(
            (e as Map<Object?, Object?>).map(
              (Object? k, Object? v) =>
                  MapEntry<String, Object?>(k.toString(), v),
            ),
          ),
      ]);
}

class _Building {
  _Building(this.original)
    : values = original.values,
      source = original.passportDataSource,
      effectiveSeq = original.seq,
      entryHash = original.hash;

  final RegisterEntry original;
  FormCValues values;
  PassportDataSource source;
  int effectiveSeq;
  String entryHash;
  final List<int> corrections = <int>[];
  DateTime? filedAt;
  String filingReference = '';
  DateTime? departedAt;
  int? departedSeq;
  DateTime? departureReportedAt;
  String departureReference = '';

  void applyCorrection(RegisterEntry e) {
    values = e.values;
    source = e.passportDataSource;
    effectiveSeq = e.seq;
    entryHash = e.hash;
    corrections.add(e.seq);
  }

  void applyFiling(RegisterEntry e) {
    // The first confirmation stands; a later one does not overwrite the time
    // the operator first said they had filed.
    filedAt ??= e.recordedAt;
    if (filingReference.isEmpty) filingReference = e.filingReference;
  }

  void applyDeparture(RegisterEntry e) {
    // The latest departure is in force; a report made against an earlier time
    // still stands, because the operator did send it.
    departedAt = parseLocalDateTime(e.values[departedAtKey] ?? '');
    departedSeq = e.seq;
  }

  void applyDepartureReported(RegisterEntry e) {
    departureReportedAt ??= e.recordedAt;
    if (departureReference.isEmpty) departureReference = e.filingReference;
  }

  GuestView build() => GuestView(
    guestId: original.guestId,
    preparedSeq: original.seq,
    effectiveSeq: effectiveSeq,
    entryHash: entryHash,
    preparedAt: original.recordedAt,
    values: values,
    passportDataSource: source,
    correctionSeqs: List<int>.unmodifiable(corrections),
    filedAt: filedAt,
    filingReference: filingReference,
    departedAt: departedAt,
    departedSeq: departedSeq,
    departureReportedAt: departureReportedAt,
    departureReference: departureReference,
  );
}
