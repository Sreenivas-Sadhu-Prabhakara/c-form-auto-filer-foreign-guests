import 'dart:async';

import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../domain/export.dart';
import '../domain/form_c.dart';
import '../domain/law.dart';
import '../domain/register.dart';
import '../domain/settings.dart';
import 'app_scope.dart';
import 'guest_form_screen.dart';
import 'guest_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The register: every guest prepared, how long is left to report each
/// arrival, and each departure that still has to be reported.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // The countdowns are against wall-clock time, so the page refreshes itself.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final RegisterStore store = RegisterScope.of(context);
    final OperatorSettings settings = store.settings;
    final List<GuestView> guests = store.register.guests();
    final DateTime now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Foreigner register'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const NotSubmittedBanner(full: notSubmittedWarning),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: <Widget>[
                if (store.loadError != null)
                  NoticeCard(
                    title: 'The stored register could not be read',
                    tone: NoticeTone.alert,
                    lines: <String>[store.loadError!],
                  ),
                if (!store.persistent)
                  const NoticeCard(
                    title: 'Nothing is being saved',
                    tone: NoticeTone.alert,
                    lines: <String>[
                      'This device gave the app nowhere to write, so the '
                          'register exists only until the app closes.',
                    ],
                  ),
                if (settings.outdated.isNotEmpty)
                  NoticeCard(
                    title: 'Saved settings the law has moved past',
                    tone: NoticeTone.caution,
                    lines: settings.outdated,
                    trailing: settings.reportingWindowHours > arrivalReportHours
                        ? OutlinedButton(
                            onPressed: store.takeLegalWindow,
                            child: const Text('Use 24 hours'),
                          )
                        : null,
                  ),
                _summary(context, guests, settings, now),
                if (!settings.exportsAllowed)
                  NoticeCard(
                    title: 'Exports are shut until you check two things',
                    tone: NoticeTone.caution,
                    lines: settings.exportBlockReasons,
                    trailing: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                      child: const Text('Open Settings'),
                    ),
                  ),
                if (guests.isEmpty)
                  const NoticeCard(
                    title: 'The register holds no guests',
                    tone: NoticeTone.neutral,
                    lines: <String>[
                      'That means nothing has been entered here. It does not '
                          'mean nothing is due to be reported.',
                    ],
                  )
                else
                  ...guests.map(
                    (GuestView g) => _GuestTile(
                      guest: g,
                      status: reportingStatus(g, settings, now),
                      departure: departureStatus(g, now),
                    ),
                  ),
                if (guests.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _exportRegister(context, store),
                    icon: const Icon(Icons.table_view_outlined),
                    label: Text(
                      settings.exportsAllowed
                          ? 'Export the whole register as CSV'
                          : 'Export blocked - see above',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                ChainCheckLine(check: store.register.verify()),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const GuestFormScreen()),
        ),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add a guest'),
      ),
    );
  }

  Widget _summary(
    BuildContext context,
    List<GuestView> guests,
    OperatorSettings settings,
    DateTime now,
  ) {
    final int notConfirmed = guests
        .where((GuestView g) => !g.filingConfirmed)
        .length;
    final int past = guests
        .where(
          (GuestView g) =>
              reportingStatus(g, settings, now).state == WindowState.pastWindow,
        )
        .length;
    final int departuresDue = guests
        .where((GuestView g) => departureStatus(g, now).needsAction)
        .length;
    // Still staying, or left unrecorded (every guest saved before departures
    // were tracked): the app cannot tell, so it counts them rather than say 0.
    final int noDeparture = guests.where((GuestView g) => !g.departed).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${guests.length} guest(s) prepared - $notConfirmed not yet '
            'confirmed as filed',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '${past == 0 ? 'None' : '$past'} past the arrival report limit. '
            '$departuresDue departure(s) still to report.'
            '${noDeparture == 0 ? '' : ' $noDeparture guest(s) with no departure recorded: still staying, or record when they left.'}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: past == 0 && departuresDue == 0 ? null : AppTheme.alertInk,
              fontWeight: past == 0 && departuresDue == 0
                  ? FontWeight.w400
                  : FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reportingWindowCaveat,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportRegister(
    BuildContext context,
    RegisterStore store,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!store.settings.exportsAllowed) {
      messenger.showSnackBar(
        SnackBar(content: Text(store.settings.exportBlockReasons.first)),
      );
      return;
    }
    final DateTime now = DateTime.now();
    final String contents = registerCsv(
      guests: store.register.guests(),
      settings: store.settings,
      chain: store.register.verify(),
      now: now,
    );
    try {
      final String path = await store.writeExport(
        '${exportFileName(kind: 'register', now: now)}.csv',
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
        SnackBar(content: Text('The export could not be written: $error')),
      );
    }
  }
}

class _GuestTile extends StatelessWidget {
  const _GuestTile({
    required this.guest,
    required this.status,
    required this.departure,
  });

  final GuestView guest;
  final WindowStatus status;
  final DepartureStatus departure;

  @override
  Widget build(BuildContext context) {
    final FormCValues masked = guest.maskedValues;
    final Color ink = switch (status.state) {
      WindowState.pastWindow ||
      WindowState.arrivalNotRecorded => AppTheme.alertInk,
      WindowState.nearingEnd => AppTheme.cautionInk,
      WindowState.filingConfirmed => AppTheme.confirmedInk,
      WindowState.withinWindow => Theme.of(
        context,
      ).colorScheme.onSurfaceVariant,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        title: Text(
          guest.displayName,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 4),
            Text(
              '${guest.guestId} - '
              '${masked['nationality_code'] ?? '???'} - '
              'passport ${masked['passport_number'] ?? ''}',
            ),
            const SizedBox(height: 4),
            Text(
              '${status.regime.formName}: '
              '${guest.filingConfirmed ? 'FILED ON PORTAL - you confirmed it' : 'PREPARED - not filed'}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: guest.filingConfirmed
                    ? AppTheme.confirmedInk
                    : AppTheme.cautionInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(status.headline, style: TextStyle(color: ink)),
            if (guest.departed)
              Text(
                departure.headline,
                style: TextStyle(
                  color: departure.state == DepartureState.pastWindow
                      ? AppTheme.alertInk
                      : departure.needsAction
                      ? AppTheme.cautionInk
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            if (guest.corrected)
              Text(
                'Corrected: entry ${guest.correctionSeqs.join(', ')} '
                'supersedes earlier details',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GuestScreen(guestId: guest.guestId),
          ),
        ),
      ),
    );
  }
}
