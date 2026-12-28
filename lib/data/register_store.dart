/// Holding the register on the device: one JSON document, written atomically.
///
/// There is no server, no account and no sync. Nothing in this file opens a
/// socket, and nothing in this app does.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/form_c.dart';
import '../domain/law.dart';
import '../domain/register.dart';
import '../domain/settings.dart';

const String registerFileFormat = 'cform-register-file-v1';

/// Where the document lives. Abstracted so the app can be driven in a test
/// without touching the real file system.
abstract class RegisterFile {
  /// Null when there is nothing stored yet.
  Future<String?> read();

  Future<void> write(String contents);

  /// Shown in Settings so the operator knows exactly which file holds the
  /// passport data, and can back it up or delete it.
  String get location;
}

/// A real file in the app's own private directory.
class LocalRegisterFile implements RegisterFile {
  LocalRegisterFile(this.path);

  final String path;

  @override
  String get location => path;

  @override
  Future<String?> read() async {
    final File file = File(path);
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String contents) async {
    final File temporary = File('$path.writing');
    await temporary.parent.create(recursive: true);
    await temporary.writeAsString(contents, flush: true);
    await temporary.rename(path);
  }
}

/// For tests and for the case where the device refuses the app a directory:
/// the register still works for this run, and the UI says it is not being kept.
class MemoryRegisterFile implements RegisterFile {
  MemoryRegisterFile([this._contents]);

  String? _contents;

  @override
  String get location => 'not stored on disk (this session only)';

  @override
  Future<String?> read() async => _contents;

  @override
  Future<void> write(String contents) async => _contents = contents;
}

/// The app's single source of truth.
class RegisterStore extends ChangeNotifier {
  RegisterStore(this._file, {this.persistent = true});

  final RegisterFile _file;

  /// False when the device gave the app nowhere to write.
  final bool persistent;

  ForeignerRegister _register = ForeignerRegister.empty();
  OperatorSettings _settings = const OperatorSettings();
  String? _loadError;
  bool _loaded = false;

  ForeignerRegister get register => _register;
  OperatorSettings get settings => _settings;
  bool get loaded => _loaded;

  /// Non-null when the stored document could not be read. The app shows this
  /// instead of the register: a file that will not parse must never load as
  /// an empty, reassuring list.
  String? get loadError => _loadError;

  String get fileLocation => _file.location;

  Future<void> load() async {
    try {
      final String? raw = await _file.read();
      if (raw == null || raw.trim().isEmpty) {
        _loaded = true;
        notifyListeners();
        return;
      }
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('The register file is not a JSON object.');
      }
      final Object? format = decoded['format'];
      if (format != registerFileFormat) {
        throw FormatException(
          'The register file says its format is "$format"; this build writes '
          '"$registerFileFormat". It was probably written by a different '
          'version of this tool.',
        );
      }
      _settings = OperatorSettings.fromJson(
        (decoded['settings'] as Map<Object?, Object?>? ?? <Object?, Object?>{})
            .map(
              (Object? k, Object? v) =>
                  MapEntry<String, Object?>(k.toString(), v),
            ),
      );
      _register = ForeignerRegister.fromJson(
        (decoded['entries'] as List<Object?>?) ?? const <Object?>[],
      );
      _loaded = true;
    } on Object catch (error) {
      _loadError =
          'The register on this device could not be read, so it is not being '
          'shown. Nothing has been changed or deleted. Details: $error';
      _loaded = true;
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    if (!persistent) {
      notifyListeners();
      return;
    }
    try {
      await _file.write(
        const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'format': registerFileFormat,
          'settings': _settings.toJson(),
          'entries': _register.toJson(),
        }),
      );
    } on Object catch (error) {
      _loadError =
          'The last change could not be written to the device. It is in this '
          'session only and will be lost when the app closes. Details: $error';
    }
    notifyListeners();
  }

  /// Appends a prepared report draft. Throws [RegisterRuleViolation] when the
  /// draft is not fit to be recorded.
  Future<RegisterEntry> prepare({
    required FormCValues values,
    required PassportDataSource passportDataSource,
  }) async {
    final (ForeignerRegister next, RegisterEntry entry) = _register.prepare(
      values: <String, String>{..._settings.establishmentValues, ...values},
      passportDataSource: passportDataSource,
      recordedAt: DateTime.now().toUtc(),
    );
    _register = next;
    await _persist();
    return entry;
  }

  Future<RegisterEntry> correct({
    required int supersedesSeq,
    required FormCValues values,
    required PassportDataSource passportDataSource,
    required String note,
  }) async {
    final (ForeignerRegister next, RegisterEntry entry) = _register.correct(
      supersedesSeq: supersedesSeq,
      values: values,
      passportDataSource: passportDataSource,
      recordedAt: DateTime.now().toUtc(),
      note: note,
    );
    _register = next;
    await _persist();
    return entry;
  }

  Future<RegisterEntry> confirmFiledOnPortal({
    required String guestId,
    required String filingReference,
    String note = '',
  }) async {
    final (ForeignerRegister next, RegisterEntry entry) = _register
        .confirmFiledOnPortal(
          guestId: guestId,
          recordedAt: DateTime.now().toUtc(),
          filingReference: filingReference,
          note: note,
        );
    _register = next;
    await _persist();
    return entry;
  }

  Future<RegisterEntry> recordDeparture({
    required String guestId,
    required DateTime departedAt,
    String note = '',
  }) async {
    final (ForeignerRegister next, RegisterEntry entry) = _register
        .recordDeparture(
          guestId: guestId,
          departedAt: departedAt,
          recordedAt: DateTime.now().toUtc(),
          note: note,
        );
    _register = next;
    await _persist();
    return entry;
  }

  Future<RegisterEntry> confirmDepartureReported({
    required String guestId,
    required String filingReference,
  }) async {
    final (ForeignerRegister next, RegisterEntry entry) = _register
        .confirmDepartureReported(
          guestId: guestId,
          recordedAt: DateTime.now().toUtc(),
          filingReference: filingReference,
        );
    _register = next;
    await _persist();
    return entry;
  }

  /// The one action that replaces a saved window longer than the law's.
  Future<void> takeLegalWindow() => updateSettings(
    _settings.copyWith(reportingWindowHours: arrivalReportHours),
  );

  Future<void> updateSettings(OperatorSettings settings) async {
    _settings = settings;
    await _persist();
  }

  /// Writes an export beside the register file and returns its path.
  ///
  /// Nothing is transmitted. The operator moves the file themselves.
  Future<String> writeExport(String fileName, String contents) async {
    final RegisterFile file = _file;
    if (file is! LocalRegisterFile) {
      throw StateError('This build has nowhere on disk to put an export.');
    }
    final Directory directory = File(file.path).parent;
    final File out = File('${directory.path}/$fileName');
    await out.writeAsString(contents, flush: true);
    return out.path;
  }
}
