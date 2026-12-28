import 'package:cform_register/data/register_store.dart';
import 'package:cform_register/domain/form_c.dart';
import 'package:cform_register/domain/register.dart';
import 'package:cform_register/domain/settings.dart';
import 'package:cform_register/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The ICAO 9303 specimen zone, as the operator would paste it.
const String specimenMrz =
    'P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<\n'
    'L898902C36UTO7408122F1204159ZE184226B<<<<<10';

Future<RegisterStore> openApp(
  WidgetTester tester, {
  OperatorSettings? settings,
}) async {
  // A tall window so the whole long form is built and reachable.
  tester.view.physicalSize = const Size(1200, 4200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final RegisterStore store = RegisterStore(MemoryRegisterFile());
  await store.load();
  if (settings != null) await store.updateSettings(settings);
  await tester.pumpWidget(CFormRegisterApp(store: store));
  await tester.pumpAndSettle();
  // The home screen keeps a one-minute timer for its countdowns; tearing the
  // tree down cancels it so the test does not end with a pending timer.
  addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
  return store;
}

const OperatorSettings configured = OperatorSettings(
  establishmentName: 'Hill View Homestay',
  establishmentAddress: '12 Market Road, Madikeri',
  layoutCheckedVersion: formCLayoutVersion,
  reportingWindowChecked: true,
);

void main() {
  testWidgets('the home screen never stops saying nothing is submitted', (
    WidgetTester tester,
  ) async {
    await openApp(tester);
    expect(
      find.textContaining('Nothing is sent to any portal'),
      findsOneWidget,
    );
    expect(find.text('Foreigner register'), findsOneWidget);
  });

  testWidgets('an empty register is not reported as all clear', (
    WidgetTester tester,
  ) async {
    await openApp(tester);
    expect(find.text('The register holds no guests'), findsOneWidget);
    expect(
      find.textContaining('It does not mean nothing is due to be reported.'),
      findsOneWidget,
    );
  });

  testWidgets('guests with no departure recorded are counted, not hidden', (
    WidgetTester tester,
  ) async {
    // A register from before the update has no departure entries at all; the
    // summary must not read "0 departure(s) still to report" as all clear.
    final RegisterStore store = await openApp(tester, settings: configured);
    await store.prepare(
      values: <String, String>{
        'surname': 'ERIKSSON',
        'given_names': 'ANNA MARIA',
        'sex': 'F',
        'date_of_birth': '1974-08-12',
        'nationality_code': 'UTO',
        'nationality_name': 'Utopian',
        'passport_number': 'L898902C3',
        'passport_valid_until': '2031-04-15',
        'arrived_at_property_at': '2025-10-02T12:00',
      },
      passportDataSource: PassportDataSource.mrzVerified,
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('1 guest(s) with no departure recorded'),
      findsOneWidget,
    );
  });

  testWidgets('a fresh install says exports are shut and why', (
    WidgetTester tester,
  ) async {
    await openApp(tester);
    expect(
      find.text('Exports are shut until you check two things'),
      findsOneWidget,
    );
    expect(
      find.textContaining('current Form III on the portal'),
      findsOneWidget,
    );
  });

  testWidgets('a clean MRZ fills the Form III fields and records as PREPARED', (
    WidgetTester tester,
  ) async {
    final RegisterStore store = await openApp(tester, settings: configured);

    await tester.tap(find.text('Add a guest'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('mrz-input')),
      specimenMrz,
    );
    await tester.tap(find.text('Read the zone'));
    await tester.pumpAndSettle();

    expect(
      find.text('Zone read: every ICAO 9303 check digit matches'),
      findsOneWidget,
    );
    expect(
      find.textContaining('passport number check digit matches'),
      findsOneWidget,
    );

    final TextField surname = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('field-surname')),
    );
    expect(surname.controller!.text, 'ERIKSSON');
    final TextField passport = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('field-passport_number')),
    );
    expect(passport.controller!.text, 'L898902C3');

    await tester.enterText(
      find.byKey(const ValueKey<String>('field-nationality_name')),
      'Utopian',
    );
    // The clock button fills the arrival time.
    await tester.tap(find.byTooltip('Use the clock now'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Record as PREPARED'));
    await tester.pumpAndSettle();

    expect(store.register.entries, hasLength(1));
    final GuestView guest = store.register.guests().single;
    expect(guest.values['surname'], 'ERIKSSON');
    expect(guest.passportDataSource, PassportDataSource.mrzVerified);
    expect(guest.filingConfirmed, isFalse);

    // Back on the register, with the number masked.
    expect(find.text('ERIKSSON, ANNA MARIA'), findsOneWidget);
    expect(find.textContaining('passport ******2C3'), findsOneWidget);
    expect(find.text('Form III: PREPARED - not filed'), findsOneWidget);
    expect(find.textContaining('L898902C3'), findsNothing);
  });

  testWidgets('a corrupted MRZ is refused loudly and fills nothing', (
    WidgetTester tester,
  ) async {
    await openApp(tester, settings: configured);

    await tester.tap(find.text('Add a guest'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('mrz-input')),
      specimenMrz.replaceFirst('L898902C36', 'M898902C36'),
    );
    await tester.tap(find.text('Read the zone'));
    await tester.pumpAndSettle();

    expect(
      find.text('MRZ NOT READ - no passport data was taken from it'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Nothing from it has been put into the fields'),
      findsOneWidget,
    );

    final TextField passport = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('field-passport_number')),
    );
    expect(passport.controller!.text, isEmpty);
    final TextField surname = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('field-surname')),
    );
    expect(surname.controller!.text, isEmpty);
  });

  testWidgets('a draft with fields missing is refused, and says which', (
    WidgetTester tester,
  ) async {
    final RegisterStore store = await openApp(tester, settings: configured);

    await tester.tap(find.text('Add a guest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record as PREPARED'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Not recorded:'), findsOneWidget);
    expect(
      find.textContaining('Surname: Needed before filing'),
      findsOneWidget,
    );
    expect(store.register.entries, isEmpty);
  });

  testWidgets('typing passport details by hand is not recorded as verified', (
    WidgetTester tester,
  ) async {
    final RegisterStore store = await openApp(tester, settings: configured);

    await tester.tap(find.text('Add a guest'));
    await tester.pumpAndSettle();

    for (final (String key, String value) in <(String, String)>[
      ('field-surname', 'MUSTERMANN'),
      ('field-given_names', 'ERIKA'),
      ('field-date_of_birth', '1990-01-01'),
      ('field-nationality_code', 'DEU'),
      ('field-nationality_name', 'German'),
      ('field-passport_number', 'C01X0006H'),
      ('field-passport_valid_until', '2031-01-01'),
    ]) {
      await tester.enterText(find.byKey(ValueKey<String>(key)), value);
    }
    await tester.tap(find.byKey(const ValueKey<String>('field-sex')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Female (F)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Use the clock now'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Record as PREPARED'));
    await tester.pumpAndSettle();

    final GuestView guest = store.register.guests().single;
    expect(guest.values['sex'], 'F');
    expect(
      guest.passportDataSource,
      PassportDataSource.typedByOperator,
      reason: 'nothing was verified against a zone',
    );
    expect(
      find.text('Passport fields: typed, no MRZ check digits verified'),
      findsNothing,
      reason: 'that notice belongs on the guest screen, not the register',
    );
  });

  testWidgets('recording a filing needs the tick and the portal reference', (
    WidgetTester tester,
  ) async {
    final RegisterStore store = await openApp(tester, settings: configured);
    await store.prepare(
      values: <String, String>{
        'surname': 'ERIKSSON',
        'given_names': 'ANNA MARIA',
        'sex': 'F',
        'date_of_birth': '1974-08-12',
        'nationality_code': 'UTO',
        'nationality_name': 'Utopian',
        'passport_number': 'L898902C3',
        'passport_valid_until': '2031-04-15',
        'arrived_at_property_at': '2026-12-14T21:30',
      },
      passportDataSource: PassportDataSource.mrzVerified,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ERIKSSON, ANNA MARIA'));
    await tester.pumpAndSettle();

    expect(find.text('PREPARED - not filed'), findsOneWidget);
    expect(
      find.textContaining('It has not been sent anywhere.'),
      findsOneWidget,
    );

    await tester.tap(find.text('I have filed this on the portal myself'));
    await tester.pumpAndSettle();

    final Finder record = find.widgetWithText(FilledButton, 'Record it');
    expect(tester.widget<FilledButton>(record).onPressed, isNull);

    await tester.tap(find.text('I filed it myself on the portal'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(record).onPressed,
      isNull,
      reason: 'the portal reference is still blank',
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Portal acknowledgement / reference'),
      'FRRO-ACK-123',
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(record).onPressed, isNotNull);

    await tester.tap(record);
    await tester.pumpAndSettle();

    final GuestView guest = store.register.guests().single;
    expect(guest.filingConfirmed, isTrue);
    expect(guest.filingReference, 'FRRO-ACK-123');
    expect(
      store.register.entries.last.kind,
      RegisterEntryKind.filingConfirmedByOperator,
    );
    expect(store.register.verify().ok, isTrue);
  });

  // The Form III update's new screens at phone size and large text: an
  // overflow fails the test.
  for (final double scale in <double>[1.0, 1.3]) {
    testWidgets('phone, text x$scale: saved 48h window, then a departure', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final RegisterStore store = RegisterStore(MemoryRegisterFile());
      await store.load();
      await store.updateSettings(configured.copyWith(reportingWindowHours: 48));
      await store.prepare(
        values: <String, String>{
          'surname': 'ERIKSSON',
          'given_names': 'ANNA MARIA',
          'sex': 'F',
          'date_of_birth': '1974-08-12',
          'nationality_code': 'UTO',
          'nationality_name': 'Utopian',
          'passport_number': 'L898902C3',
          'passport_valid_until': '2031-04-15',
          'arrived_at_property_at': '2026-12-14T21:30',
        },
        passportDataSource: PassportDataSource.mrzVerified,
      );
      await tester.pumpWidget(CFormRegisterApp(store: store));
      await tester.pumpAndSettle();
      addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));

      expect(
        find.text('Saved settings the law has moved past'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Use 24 hours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use 24 hours'));
      await tester.pumpAndSettle();
      expect(store.settings.reportingWindowHours, 24);
      expect(find.text('Saved settings the law has moved past'), findsNothing);

      await tester.tap(find.text('ERIKSSON, ANNA MARIA'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Departure not recorded'), 200);
      final Finder depart = find.text('Record the departure');
      await tester.scrollUntilVisible(depart, 200);
      await tester.tap(depart);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Date and time the guest left'),
        '2026-12-17T09:00',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Record it'));
      await tester.pumpAndSettle();
      expect(store.register.guests().single.departed, isTrue);
      await tester.scrollUntilVisible(
        find.text('Departed 2026-12-17T09:00'),
        -200,
      );

      final Finder reported = find.text(
        'I have reported the departure on the portal',
      );
      await tester.scrollUntilVisible(reported, 200);
      await tester.ensureVisible(reported);
      await tester.pumpAndSettle();
      await tester.tap(reported);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('I filed it myself on the portal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I filed it myself on the portal'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Portal acknowledgement / reference'),
        'DEP-1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Record it'));
      await tester.pumpAndSettle();
      expect(store.register.guests().single.departureReference, 'DEP-1');
      expect(store.register.verify().ok, isTrue);
    });
  }
}
