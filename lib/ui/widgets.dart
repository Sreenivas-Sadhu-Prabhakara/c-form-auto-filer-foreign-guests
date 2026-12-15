import 'package:flutter/material.dart';

import '../domain/register.dart';
import 'theme.dart';

/// The notice that must never leave the screen: this tool does not submit.
class NotSubmittedBanner extends StatelessWidget {
  const NotSubmittedBanner({required this.full, super.key});

  /// The full sentence, from `notSubmittedWarning`.
  final String full;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.alertInk,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text('This tool does not submit anything'),
            content: Text(full),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Understood'),
              ),
            ],
          ),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Prepares and exports only. Nothing is sent to any portal. '
                  'You file it yourself.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bordered notice. [tone] picks the colour; the text is always readable
/// against the page, never white-on-colour.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    required this.title,
    required this.lines,
    this.tone = NoticeTone.caution,
    this.trailing,
    super.key,
  });

  final String title;
  final List<String> lines;
  final NoticeTone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Color ink = switch (tone) {
      NoticeTone.alert => AppTheme.alertInk,
      NoticeTone.caution => AppTheme.cautionInk,
      NoticeTone.confirmed => AppTheme.confirmedInk,
      NoticeTone.neutral => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: ink),
          ),
          for (final String line in lines) ...<Widget>[
            const SizedBox(height: 6),
            Text(line, style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (trailing != null) ...<Widget>[
            const SizedBox(height: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

enum NoticeTone { alert, caution, confirmed, neutral }

/// A label and its value, the way the Form C sheet reads.
class FieldRow extends StatelessWidget {
  const FieldRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: text.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value.trim().isEmpty ? '(blank)' : value,
            style: text.bodyLarge?.copyWith(
              fontWeight: value.trim().isEmpty
                  ? FontWeight.w400
                  : FontWeight.w600,
              fontStyle: value.trim().isEmpty
                  ? FontStyle.italic
                  : FontStyle.normal,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reports a chain check. Never silently green: it always says how many
/// entries were re-hashed.
class ChainCheckLine extends StatelessWidget {
  const ChainCheckLine({required this.check, super.key});

  final ChainCheck check;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          check.ok ? Icons.link : Icons.link_off,
          size: 18,
          color: check.ok ? AppTheme.confirmedInk : AppTheme.alertInk,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            check.summary,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: check.ok ? null : AppTheme.alertInk,
              fontWeight: check.ok ? FontWeight.w400 : FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
