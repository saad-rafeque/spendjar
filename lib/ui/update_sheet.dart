import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../services/native.dart';
import '../services/updater.dart';
import '../state/app_state.dart';
import 'widgets.dart';

bool _open = false;

/// Release notes, download progress and the install button for the update in
/// [Updater.available]. Does nothing when there is none or it is showing.
Future<void> showUpdateSheet(BuildContext context) async {
  final updater = AppScope.read(context).updater;
  if (updater.available == null || _open) return;
  _open = true; // cleared when the sheet is disposed
  await showAppSheet(context, (_) => _UpdateSheet(updater));
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet(this.updater);
  final Updater updater;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  Updater get updater => widget.updater;

  @override
  void dispose() {
    _open = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final p = context.palette;
      final u = updater.available!;
      final downloading = updater.stage == UpdateStage.downloading;
      final percent = updater.progress == null ? null : (updater.progress! * 100).floor();
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$appName ${u.version} is available', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'You have ${Native.version}.${u.size == null ? '' : ' Download size ${(u.size! / 1e6).toStringAsFixed(1)} MB.'}',
              style: context.text.bodySmall,
            ),
            if (u.notes.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text("What's new", style: context.text.titleSmall),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
                child: SingleChildScrollView(child: Text(_plain(u.notes), style: context.text.bodyMedium)),
              ),
            ],
            const SizedBox(height: 18),
            if (updater.error != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.triangleAlert, size: 18, color: p.danger),
                  const SizedBox(width: 10),
                  Expanded(child: Text(updater.error!, style: context.text.bodyMedium!.copyWith(color: p.danger))),
                ],
              ),
              const SizedBox(height: 18),
            ],
            if (downloading) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: updater.progress, minHeight: 6, color: p.chart, backgroundColor: p.hairline),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: Text(percent == null ? 'Downloading…' : 'Downloading… $percent%', style: context.text.labelMedium)),
                  TextButton(onPressed: updater.cancel, child: const Text('Cancel')),
                ],
              ),
            ] else ...[
              FilledButton(
                onPressed: u.apk == null
                    ? () {
                        Navigator.pop(context);
                        Native.openUrl(u.page);
                      }
                    : updater.downloadAndInstall,
                child: Text(
                  u.apk == null
                      ? 'Open download page'
                      : updater.stage == UpdateStage.ready
                      ? 'Install'
                      : updater.error == null
                      ? 'Update now'
                      : 'Try again',
                ),
              ),
              Center(
                child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
              ),
            ],
            Text(
              'Android asks you to confirm, and the first time to allow installs from $appName. Your expenses stay as they are.',
              style: context.text.labelSmall,
            ),
          ],
        ),
      );
    },
  );

  /// GitHub's notes are Markdown; drop the marks that look like noise in plain text.
  static String _plain(String md) => md
      .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
      .replaceAll('**', '')
      .replaceAll(RegExp(r'^\s*[*-]\s+', multiLine: true), '• ');
}
