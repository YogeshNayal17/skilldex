import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.skill});

  final Skill skill;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Future<SkillDetail> _future = Api.skill(widget.skill.id);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.skill.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Open on skills.sh',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => _open(
              'https://www.skills.sh/${widget.skill.source.contains('/') ? '' : 'site/'}${widget.skill.id}',
            ),
          ),
        ],
      ),
      body: FutureBuilder<SkillDetail>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () =>
                          setState(() => _future = Api.skill(widget.skill.id)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _DetailBody(detail: snap.data!);
        },
      ),
    );
  }
}

Future<void> _open(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.detail});

  final SkillDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = detail;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(d.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          d.source,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        if (d.topics.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [for (final t in d.topics) Chip(label: Text(t))],
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            if (d.installs != null) _Stat('Installs', d.installs!),
            if (d.githubStars != null) _Stat('GitHub stars', d.githubStars!),
            if (d.firstSeen != null) _Stat('First seen', d.firstSeen!),
          ],
        ),
        if (d.installCommand != null) ...[
          const _SectionTitle('Install'),
          _InstallCommand(command: d.installCommand!),
        ],
        if (d.summaryHtml.isNotEmpty) ...[
          const _SectionTitle('Summary'),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HtmlWidget(d.summaryHtml, onTapUrl: _onTapUrl),
            ),
          ),
        ],
        if (d.audits.isNotEmpty) ...[
          const _SectionTitle('Security audits'),
          for (final a in d.audits) _AuditRow(audit: a),
        ],
        if (d.skillMdHtml.isNotEmpty) ...[
          const _SectionTitle('SKILL.md'),
          HtmlWidget(
            d.skillMdHtml,
            onTapUrl: _onTapUrl,
            customStylesBuilder: (el) => switch (el.localName) {
              'pre' => {
                'background-color': '#80808022',
                'padding': '12px',
                'border-radius': '8px',
              },
              'code' => {'font-family': 'monospace'},
              'table' => {'border': '1px solid #80808066'},
              'td' ||
              'th' => {'border': '1px solid #80808066', 'padding': '4px'},
              _ => null,
            },
          ),
        ],
        if (d.repositoryUrl != null) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => _open(d.repositoryUrl!),
            icon: const Icon(Icons.code),
            label: const Text('View repository'),
          ),
        ],
      ],
    );
  }

  static bool _onTapUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final target = uri.hasScheme
        ? uri
        : Uri.parse('https://www.skills.sh').resolveUri(uri);
    launchUrl(target, mode: LaunchMode.externalApplication);
    return true;
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        Text(value, style: theme.textTheme.titleMedium),
      ],
    );
  }
}

class _InstallCommand extends StatelessWidget {
  const _InstallCommand({required this.command});

  final String command;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: SelectableText(
                command,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Copy',
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: command));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(content: Text('Install command copied')),
                  );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.audit});

  final Audit audit;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (audit.status.toLowerCase()) {
      'pass' => (Colors.green, Icons.check_circle),
      'warn' => (Colors.orange, Icons.warning_amber),
      'fail' => (Colors.red, Icons.error),
      _ => (Colors.grey, Icons.help_outline),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: color),
      title: Text(audit.provider),
      trailing: Text(
        audit.status,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
