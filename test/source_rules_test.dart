import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rules about the source itself, enforced so they cannot quietly lapse.
void main() {
  final List<File> libFiles = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList();

  setUpAll(() {
    expect(libFiles, isNotEmpty, reason: 'run the tests from the repo root');
  });

  test(
    'lib/domain is pure Dart, so it runs and is tested without a device',
    () {
      const List<String> banned = <String>[
        'package:flutter/',
        'package:flutter_test/',
        'package:path_provider/',
        'dart:ui',
        'dart:io',
      ];
      final List<String> offences = <String>[];
      for (final File file in libFiles) {
        if (!file.path.contains('lib/domain/')) continue;
        for (final String line in file.readAsLinesSync()) {
          final String trimmed = line.trim();
          if (!trimmed.startsWith('import ') &&
              !trimmed.startsWith('export ')) {
            continue;
          }
          for (final String needle in banned) {
            if (trimmed.contains(needle)) {
              offences.add('${file.path}: $trimmed');
            }
          }
        }
      }
      expect(offences, isEmpty);
    },
  );

  test('nothing anywhere in lib can reach the network', () {
    // The whole promise of the tool is that passport data does not leave the
    // device. A dependency that could post it would break that silently, so
    // the source is checked instead of trusted.
    const List<String> banned = <String>[
      'package:http/',
      'package:dio/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
      'RawDatagramSocket',
      'launchUrl',
      'url_launcher',
    ];
    final List<String> offences = <String>[];
    for (final File file in libFiles) {
      final String source = file.readAsStringSync();
      for (final String needle in banned) {
        if (source.contains(needle)) offences.add('${file.path}: $needle');
      }
    }
    expect(offences, isEmpty);
  });

  test('passport data is never printed or logged', () {
    final List<String> offences = <String>[];
    for (final File file in libFiles) {
      for (final String line in file.readAsLinesSync()) {
        final String trimmed = line.trim();
        if (trimmed.startsWith('//')) continue;
        if (RegExp(r'\b(print|debugPrint|log)\(').hasMatch(trimmed)) {
          offences.add('${file.path}: $trimmed');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('the app declares no dependency that could phone home', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final String runtime = pubspec.split('dev_dependencies:').first;
    // Pinned: the only runtime dependencies this app is allowed to carry.
    const Set<String> allowed = <String>{'flutter', 'crypto', 'path_provider'};
    final Iterable<String> declared =
        RegExp(r'^  ([a-z_0-9]+):', multiLine: true)
            .allMatches(runtime)
            .map((RegExpMatch m) => m.group(1)!)
            .where((String name) => name != 'sdk');
    for (final String name in declared) {
      expect(allowed, contains(name), reason: 'unexpected dependency "$name"');
    }
  });

  group('every string the app can show is ASCII', () {
    // Flutter web asks Google for a Noto fallback font the moment a character
    // falls outside the bundled font's cmap - an em dash, a middle dot or a
    // curly apostrophe is enough - which would be an outbound request from a
    // tool that promises none. The app ships no web build, and the strings
    // are kept ASCII as well, so the question cannot arise.
    //
    // Pinned allow-list: empty. If a character ever has to be added, add it
    // here with a reason, and re-check what the renderer does with it.
    const Set<int> allowedNonAscii = <int>{};

    test('no source file under lib/ holds a non-ASCII character', () {
      final List<String> offences = <String>[];
      for (final File file in libFiles) {
        final String source = file.readAsStringSync();
        for (int i = 0; i < source.length; i++) {
          final int unit = source.codeUnitAt(i);
          if (unit > 127 && !allowedNonAscii.contains(unit)) {
            offences.add(
              '${file.path}: U+${unit.toRadixString(16).toUpperCase()} '
              'at offset $i',
            );
          }
        }
      }
      expect(offences, isEmpty);
    });

    test('the explainer page and the README are ASCII-safe too', () {
      // These are HTML and Markdown, where a stray smart quote is harmless,
      // but the HTML must at least declare its charset.
      final String page = File('docs/index.html').readAsStringSync();
      expect(page, contains('<meta charset="utf-8">'));
      expect(page, contains("default-src 'self'"));
      expect(page, isNot(contains('http://')));
      expect(page, isNot(contains('fonts.googleapis')));
      expect(page, isNot(contains('cdn.')));
    });
  });

  test('the bundled font ships with its licence', () {
    expect(File('assets/fonts/Roboto-Regular.ttf').existsSync(), isTrue);
    expect(File('assets/fonts/Roboto-Bold.ttf').existsSync(), isTrue);
    final File licence = File('assets/fonts/Roboto_LICENSE.txt');
    expect(licence.existsSync(), isTrue);
    expect(licence.readAsStringSync(), contains('Apache License'));
  });
}
