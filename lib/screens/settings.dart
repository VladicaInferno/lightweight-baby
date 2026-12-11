import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../cloud/drive_backup.dart';
import '../csv_io.dart';
import '../notifications.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'body_weight.dart';
import 'food_setup.dart';
import 'library.dart';
import 'plans.dart';
import 'watch.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _fileName() =>
      'lightweight_baby_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.csv';

  Future<void> _saveToDevice(BuildContext context) async {
    try {
      final csv = CsvIO.export(AppStore.instance);
      final uri = await FilePicker.saveFile(
        fileName: _fileName(),
        bytes: Uint8List.fromList(utf8.encode(csv)),
        mimeType: 'text/csv',
        dialogTitle: 'Save backup',
      );
      if (uri != null && context.mounted) toast(context, 'Backup saved');
    } catch (e) {
      if (context.mounted) toast(context, 'Export failed: $e');
    }
  }

  Future<void> _share(BuildContext context) async {
    try {
      final csv = CsvIO.export(AppStore.instance);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/${_fileName()}');
      await f.writeAsString(csv);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'text/csv')],
          subject: 'Lightweight Baby backup',
        ),
      );
    } catch (e) {
      if (context.mounted) toast(context, 'Share failed: $e');
    }
  }

  Future<void> _import(BuildContext context) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt'],
        dialogTitle: 'Choose a Lightweight Baby CSV',
      );
      if (files.isEmpty) return;
      final text = utf8.decode(
        await files.first.xFile.readAsBytes(),
        allowMalformed: true,
      );
      if (!context.mounted) return;
      final go = await confirm(
        context,
        'Import backup?',
        'Data from the file is merged with what is on this phone. Entries with the same id are replaced by the file version.',
        ok: 'Import',
      );
      if (!go) return;
      final r = CsvIO.import(AppStore.instance, text);
      final s = AppStore.instance.settings;
      if (s.reminderOn) {
        Reminders.schedule(s.reminderHour, s.reminderMinute).catchError((_) {});
      }
      if (context.mounted) toast(context, 'Imported: $r');
    } catch (e) {
      if (context.mounted) toast(context, 'Import failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final s = st.settings;
    final t = TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute);
    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const SectionTitle('Training'),
          _group([
            ListTile(
              leading: const Icon(Icons.view_list_rounded),
              title: const Text('Plans'),
              subtitle: Text(
                st.activePlan?.name ?? 'No active plan',
                style: const TextStyle(color: C.text3),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PlansScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Exercise library'),
              subtitle: Text(
                '${st.exercises.length} exercises',
                style: const TextStyle(color: C.text3),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LibraryScreen()),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.whatshot_outlined),
              title: const Text('Show warm-up sets'),
              subtitle: const Text(
                '2 warm-ups before the working set',
                style: TextStyle(color: C.text3),
              ),
              value: s.showWarmups,
              onChanged: (v) {
                s.showWarmups = v;
                st.changed();
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.light_mode_outlined),
              title: const Text('Keep screen on during workout'),
              value: s.keepScreenOn,
              onChanged: (v) {
                s.keepScreenOn = v;
                st.changed();
              },
            ),
          ]),
          const SectionTitle('Weigh-in reminder'),
          _group([
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: const Text('Daily reminder'),
              subtitle: Text(
                s.reminderOn ? 'Every day at ${t.format(context)}' : 'Off',
                style: const TextStyle(color: C.text3),
              ),
              value: s.reminderOn,
              onChanged: (v) async {
                if (v) {
                  await setupReminder(context);
                } else {
                  s.reminderOn = false;
                  st.changed();
                  await Reminders.cancel();
                }
              },
            ),
            if (s.reminderOn)
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Reminder time'),
                trailing: Text(
                  t.format(context),
                  style: disp(24, color: C.red),
                ),
                onTap: () => setupReminder(context),
              ),
          ]),
          const SectionTitle('Food AI'),
          const FoodAiCard(),
          const SectionTitle('Smartwatch'),
          const HealthConnectCard(),
          const SectionTitle('Google Drive backup'),
          const DriveBackupCard(),
          const SectionTitle('Data'),
          _group([
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Export to file (CSV)'),
              subtitle: const Text(
                'Save a full backup on the phone',
                style: TextStyle(color: C.text3),
              ),
              onTap: () => _saveToDevice(context),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share backup'),
              subtitle: const Text(
                'Send to Drive, Telegram, email…',
                style: TextStyle(color: C.text3),
              ),
              onTap: () => _share(context),
            ),
            ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: const Text('Import from CSV'),
              subtitle: const Text(
                'Merge a backup into this phone',
                style: TextStyle(color: C.text3),
              ),
              onTap: () => _import(context),
            ),
          ]),
          const SectionTitle('About'),
          _group([
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Lightweight Baby v1.3'),
              subtitle: Text(
                'Data is stored on this phone. Google Drive backup is optional and writes only to its own folder. Meal photos are sent to the Claude API (Anthropic) only when you ask for an estimate.\nExercise photos: Free Exercise DB (public domain, Unlicense).\nFont: Bebas Neue (SIL OFL).',
                style: TextStyle(color: C.text3),
              ),
            ),
          ]),
          const SizedBox(height: 24),
          Center(
            child: Opacity(
              opacity: 0.5,
              child: Text(
                'AIN\'T NOTHING BUT A PEANUT',
                style: disp(18, color: C.text3, spacing: 3),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(List<Widget> children) => Material(
    color: C.card,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

/// Connect / status / manual backup for Google Drive.
class DriveBackupCard extends StatelessWidget {
  const DriveBackupCard({super.key});

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return DateFormat('d MMM, HH:mm').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final db = DriveBackup.instance;
    return ListenableBuilder(
      listenable: db,
      builder: (context, _) {
        final children = <Widget>[];
        if (!db.connected) {
          children.add(
            ListTile(
              leading: const Icon(Icons.add_to_drive),
              title: const Text('Connect Google Drive'),
              subtitle: const Text(
                'Auto-backup to the folder "Lightweight Baby" in your Drive. The app can only see files it created.',
                style: TextStyle(color: C.text3),
              ),
              trailing: db.busy ? const _Spinner() : null,
              onTap: db.busy
                  ? null
                  : () async {
                      final err = await db.connect();
                      if (context.mounted) {
                        toast(context, err ?? 'Connected. Backup uploaded');
                      }
                    },
            ),
          );
        } else {
          final status = db.busy
              ? 'Uploading…'
              : db.lastError != null
              ? db.lastError!
              : db.lastBackup != null
              ? 'Last backup ${_ago(db.lastBackup!)}'
              : 'No backup yet';
          children.addAll([
            ListTile(
              leading: Icon(
                db.lastError != null ? Icons.cloud_off : Icons.cloud_done,
                color: db.lastError != null ? C.red : null,
              ),
              title: Text(db.email ?? 'Google Drive connected'),
              subtitle: Text(
                status,
                style: TextStyle(color: db.lastError != null ? C.red : C.text3),
              ),
            ),
            if (db.needsSignIn)
              ListTile(
                leading: const Icon(Icons.login),
                title: const Text('Sign in again'),
                onTap: () async {
                  final err = await db.connect();
                  if (context.mounted) toast(context, err ?? 'Backup uploaded');
                },
              ),
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: const Text('Back up now'),
              trailing: db.busy ? const _Spinner() : null,
              onTap: db.busy
                  ? null
                  : () async {
                      final err = await db.backup(interactive: true);
                      if (context.mounted) {
                        toast(context, err ?? 'Backup uploaded');
                      }
                    },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.autorenew),
              title: const Text('Auto backup'),
              subtitle: const Text(
                'After each workout, weigh-in or change, and at least daily',
                style: TextStyle(color: C.text3),
              ),
              value: db.auto,
              onChanged: db.setAuto,
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Disconnect'),
              subtitle: const Text(
                'Files already in Drive stay there',
                style: TextStyle(color: C.text3),
              ),
              onTap: () async {
                final go = await confirm(
                  context,
                  'Disconnect Google Drive?',
                  'Automatic backups stop. Files already in Drive are not deleted.',
                  ok: 'Disconnect',
                );
                if (go) await db.disconnect();
              },
            ),
          ]);
        }
        return Material(
          color: C.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        );
      },
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}
