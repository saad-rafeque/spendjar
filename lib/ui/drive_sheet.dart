import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/brand.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../services/drive_sync.dart';
import '../state/app_state.dart';
import 'widgets.dart';

Future<void> showDriveSheet(BuildContext context) => showAppSheet(context, (_) => const _DriveSheet());

class _DriveSheet extends StatefulWidget {
  const _DriveSheet();

  @override
  State<_DriveSheet> createState() => _DriveSheetState();
}

class _DriveSheetState extends State<_DriveSheet> {
  String? _error;

  Future<void> _signIn({bool again = false}) async {
    setState(() => _error = null);
    try {
      final app = AppScope.read(context);
      await app.drive.signIn(again: again);
      // On the first screen the restored records come next.
      if (mounted && !app.settings.onboarded && app.drive.problem == null && app.hasRecords) Navigator.pop(context);
    } on DriveCancelled {
      // The user changed their mind.
    } on DriveProblem catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drive = AppScope.of(context).drive;
    return ListenableBuilder(
      listenable: drive,
      builder: (context, _) {
        final p = context.palette;
        final body = context.text.bodyMedium!.copyWith(color: p.textMuted);
        final error = _error ?? drive.problem?.message;
        final at = drive.syncedAt;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Google Drive sync', style: context.text.titleLarge),
              const SizedBox(height: 12),
              if (drive.account == null)
                Text(
                  '$appName keeps one small file in a hidden folder of your own Google Drive and updates it when you make changes. '
                  'Sign in with the same account on another phone and everything is there. $appName cannot see your other files.',
                  style: body,
                )
              else ...[
                Text(drive.account!, style: context.text.bodyLarge),
                const SizedBox(height: 4),
                Text(
                  drive.busy
                      ? 'Syncing…'
                      : at == null
                      ? 'Not synced yet'
                      : 'Last synced ${fmt.relativeDay(at)}, ${TimeOfDay.fromDateTime(at).format(context)}',
                  style: body,
                ),
              ],
              if (error != null && !drive.busy) ...[
                const SizedBox(height: 12),
                Text(error, style: context.text.bodyMedium!.copyWith(color: p.danger)),
              ],
              const SizedBox(height: 20),
              if (drive.account == null)
                FilledButton(onPressed: drive.busy ? null : _signIn, child: Text(drive.busy ? 'Signing in…' : 'Sign in with Google'))
              else ...[
                if (drive.problem?.signIn ?? false)
                  FilledButton(onPressed: drive.busy ? null : () => _signIn(again: true), child: const Text('Sign in again'))
                else
                  FilledButton(onPressed: drive.busy ? null : drive.sync, child: const Text('Sync now')),
                Center(
                  child: TextButton.icon(
                    onPressed: drive.busy ? null : drive.signOut,
                    icon: const Icon(LucideIcons.logOut, size: 16),
                    label: const Text('Sign out'),
                  ),
                ),
                Text('Signing out keeps your data on this phone and in Drive.', style: context.text.bodySmall),
              ],
            ],
          ),
        );
      },
    );
  }
}
