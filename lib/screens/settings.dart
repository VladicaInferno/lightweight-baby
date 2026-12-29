import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../cloud/drive_backup.dart';
import '../media/now_playing.dart';
import '../csv_io.dart';
import '../notifications.dart';
import '../onboarding/hints.dart';
import '../onboarding/welcome.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'body_weight.dart';
import 'food_setup.dart';
import 'library.dart';
import 'plans.dart';
import 'watch.dart';
import '../l10n.dart';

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
        dialogTitle: tr('Save backup'),
      );
      if (uri != null && context.mounted) toast(context, tr('Backup saved'));
    } catch (e) {
      if (context.mounted) toast(context, tr('Export failed: {0}', [e]));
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
          subject: tr('Lightweight Baby backup'),
        ),
      );
    } catch (e) {
      if (context.mounted) toast(context, tr('Share failed: {0}', [e]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final s = st.settings;
    final t = TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute);
    return Scaffold(
      appBar: AppBar(title: Text(tr('SETTINGS'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          SectionTitle(tr('Language')),
          _group([
            for (final e in appLanguages.entries)
              ListTile(
                leading: Icon(
                  s.language == e.key
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: s.language == e.key ? C.red : C.text3,
                ),
                title: Text(e.value),
                onTap: () {
                  s.language = e.key;
                  st.changed();
                  // the reminder text is in the app language
                  if (s.reminderOn) {
                    Reminders.schedule(
                      s.reminderHour,
                      s.reminderMinute,
                    ).catchError((_) {});
                  }
                },
              ),
          ]),
          SectionTitle(tr('Training')),
          _group([
            ListTile(
              leading: const Icon(Icons.view_list_rounded),
              title: Text(tr('Plans')),
              subtitle: Text(
                st.activePlan?.name ?? tr('No active plan'),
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
              title: Text(tr('Exercise library')),
              subtitle: Text(
                tr('{0} exercises', [st.exercises.length]),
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
              title: Text(tr('Show warm-up sets')),
              subtitle: Text(
                tr('2 warm-ups before the working set'),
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
              title: Text(tr('Keep screen on during workout')),
              value: s.keepScreenOn,
              onChanged: (v) {
                s.keepScreenOn = v;
                st.changed();
              },
            ),
            if (NowPlaying.instance.supported)
              SwitchListTile(
                secondary: const Icon(Icons.music_note_outlined),
                title: Text(tr('Music controls during workout')),
                subtitle: Text(
                  tr('YouTube Music, YouTube, Spotify and other players'),
                  style: const TextStyle(color: C.text3),
                ),
                value: s.musicBar,
                onChanged: (v) {
                  s.musicBar = v;
                  st.changed();
                },
              ),
          ]),
          SectionTitle(tr('Weigh-in reminder')),
          _group([
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: Text(tr('Daily reminder')),
              subtitle: Text(
                s.reminderOn
                    ? tr('Every day at {0}', [t.format(context)])
                    : tr('Off'),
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
                title: Text(tr('Reminder time')),
                trailing: Text(
                  t.format(context),
                  style: disp(24, color: C.red),
                ),
                onTap: () => setupReminder(context),
              ),
          ]),
          SectionTitle(tr('Food AI')),
          const FoodAiCard(),
          SectionTitle(tr('Smartwatch')),
          const HealthConnectCard(),
          SectionTitle(tr('Google Drive backup')),
          const DriveBackupCard(),
          SectionTitle(tr('Data')),
          _group([
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(tr('Export to file (CSV)')),
              subtitle: Text(
                tr('Save a full backup on the phone'),
                style: TextStyle(color: C.text3),
              ),
              onTap: () => _saveToDevice(context),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(tr('Share backup')),
              subtitle: Text(
                tr('Send to Drive, Telegram, email…'),
                style: TextStyle(color: C.text3),
              ),
              onTap: () => _share(context),
            ),
            ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: Text(tr('Import from CSV')),
              subtitle: Text(
                tr('Merge a backup into this phone'),
                style: TextStyle(color: C.text3),
              ),
              onTap: () => importBackup(context),
            ),
          ]),
          SectionTitle(tr('Help')),
          _group([
            ListTile(
              leading: const Icon(Icons.waving_hand_outlined),
              title: Text(tr('Show welcome again')),
              subtitle: Text(
                tr('The intro from the first start'),
                style: const TextStyle(color: C.text3),
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => WelcomeFlow(
                    replay: true,
                    onDone: () => Navigator.pop(ctx),
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.lightbulb_outline),
              title: Text(tr('Show tips again')),
              subtitle: Text(
                tr('Tip cards on each screen'),
                style: const TextStyle(color: C.text3),
              ),
              onTap: () {
                Hints.resetAll();
                toast(context, tr('Tips will show again'));
              },
            ),
          ]),
          SectionTitle(tr('About')),
          _group([
            ListTile(
              leading: Icon(Icons.info_outline),
              title: Text(tr('Lightweight Baby v1.7.1')),
              subtitle: Text(
                tr(
                  'Data is stored on this phone. Google Drive backup is optional and writes only to its own folder. Meal photos are sent to the Claude API (Anthropic) only when you ask for an estimate.\nExercise photos: Free Exercise DB (public domain, Unlicense).\nFont: Bebas Neue (SIL OFL).',
                ),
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
    if (d.inMinutes < 1) return tr('just now');
    if (d.inMinutes < 60) return tr('{0} min ago', [d.inMinutes]);
    if (d.inHours < 24) return tr('{0} h ago', [d.inHours]);
    return df('d MMM, HH:mm').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final db = DriveBackup.instance;
    return ListenableBuilder(
      listenable: db,
      builder: (context, _) {
        final children = <Widget>[];
        if (!DriveBackup.available) {
          children.add(
            ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(tr('Not available in this build')),
              subtitle: Text(
                tr('Use "Export to file (CSV)" below to keep a backup.'),
                style: const TextStyle(color: C.text3),
              ),
            ),
          );
        } else if (!db.connected) {
          children.add(
            ListTile(
              leading: const Icon(Icons.add_to_drive),
              title: Text(tr('Connect Google Drive')),
              subtitle: Text(
                tr(
                  'Auto-backup to the folder "Lightweight Baby" in your Drive. The app can only see files it created.',
                ),
                style: TextStyle(color: C.text3),
              ),
              trailing: db.busy ? const _Spinner() : null,
              onTap: db.busy
                  ? null
                  : () async {
                      final err = await db.connect();
                      if (context.mounted) {
                        toast(context, err ?? tr('Connected. Backup uploaded'));
                      }
                    },
            ),
          );
        } else {
          final status = db.busy
              ? tr('Uploading…')
              : db.lastError != null
              ? db.lastError!
              : db.lastBackup != null
              ? tr('Last backup {0}', [_ago(db.lastBackup!)])
              : tr('No backup yet');
          children.addAll([
            ListTile(
              leading: Icon(
                db.lastError != null ? Icons.cloud_off : Icons.cloud_done,
                color: db.lastError != null ? C.red : null,
              ),
              title: Text(db.email ?? tr('Google Drive connected')),
              subtitle: Text(
                status,
                style: TextStyle(color: db.lastError != null ? C.red : C.text3),
              ),
            ),
            if (db.needsSignIn)
              ListTile(
                leading: const Icon(Icons.login),
                title: Text(tr('Sign in again')),
                onTap: () async {
                  final err = await db.connect();
                  if (context.mounted)
                    toast(context, err ?? tr('Backup uploaded'));
                },
              ),
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text(tr('Back up now')),
              trailing: db.busy ? const _Spinner() : null,
              onTap: db.busy
                  ? null
                  : () async {
                      final err = await db.backup(interactive: true);
                      if (context.mounted) {
                        toast(context, err ?? tr('Backup uploaded'));
                      }
                    },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.autorenew),
              title: Text(tr('Auto backup')),
              subtitle: Text(
                tr(
                  'After each workout, weigh-in or change, and at least daily',
                ),
                style: TextStyle(color: C.text3),
              ),
              value: db.auto,
              onChanged: db.setAuto,
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: Text(tr('Disconnect')),
              subtitle: Text(
                tr('Files already in Drive stay there'),
                style: TextStyle(color: C.text3),
              ),
              onTap: () async {
                final go = await confirm(
                  context,
                  tr('Disconnect Google Drive?'),
                  tr(
                    'Automatic backups stop. Files already in Drive are not deleted.',
                  ),
                  ok: tr('Disconnect'),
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

/// Picks a CSV backup and merges it into this phone. True if imported.
Future<bool> importBackup(BuildContext context) async {
  try {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt'],
      dialogTitle: tr('Choose a Lightweight Baby CSV'),
    );
    if (files.isEmpty) return false;
    final text = utf8.decode(
      await files.first.xFile.readAsBytes(),
      allowMalformed: true,
    );
    if (!context.mounted) return false;
    final go = await confirm(
      context,
      tr('Import backup?'),
      tr(
        'Data from the file is merged with what is on this phone. Entries with the same id are replaced by the file version.',
      ),
      ok: tr('Import'),
    );
    if (!go) return false;
    final r = CsvIO.import(AppStore.instance, text);
    final s = AppStore.instance.settings;
    if (s.reminderOn) {
      Reminders.schedule(s.reminderHour, s.reminderMinute).catchError((_) {});
    }
    if (context.mounted) toast(context, tr('Imported: {0}', [r]));
    return true;
  } catch (e) {
    if (context.mounted) toast(context, tr('Import failed: {0}', [e]));
    return false;
  }
}
