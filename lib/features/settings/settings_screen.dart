import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_preferences_provider.dart';
import '../../theme/design_tokens.dart';
import '../backup/backup_service.dart';
import '../host/host_profile.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _exportBackup(BuildContext context, bool isTelugu) async {
    final json = await BackupService.exportJsonBackup();
    await Clipboard.setData(ClipboardData(text: json));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isTelugu
              ? 'బ్యాకప్ JSON క్లిప్‌బోర్డ్‌కు కాపీ అయింది!'
              : 'JSON backup copied to clipboard!'),
        ),
      );
    }
  }

  Future<void> _exportCsv(BuildContext context, bool isTelugu) async {
    final csv = await BackupService.exportCollectionsCsv();
    await Clipboard.setData(ClipboardData(text: csv));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isTelugu
              ? 'వసూళ్ల CSV క్లిప్‌బోర్డ్‌కు కాపీ అయింది!'
              : 'Collections CSV copied to clipboard!'),
        ),
      );
    }
  }

  Future<void> _showRestoreDialog(BuildContext context, bool isTelugu) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTelugu ? 'బ్యాకప్ పునరుద్ధరించండి' : 'Restore Backup'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: InputDecoration(
            hintText: isTelugu
                ? 'బ్యాకప్ JSON ఇక్కడ పేస్ట్ చేయండి...'
                : 'Paste backup JSON here...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isTelugu ? 'రద్దు' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final summary = BackupService.validateBackup(ctrl.text);
              if (summary == null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Invalid backup format')),
                );
                return;
              }
              await BackupService.restoreJsonBackup(ctrl.text);
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Restored ${summary['members']} members, ${summary['chit_groups']} groups',
                    ),
                  ),
                );
              }
            },
            child: Text(isTelugu ? 'పునరుద్ధరించండి' : 'Restore'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPreferencesProvider);
    final host = ref.watch(hostProfileProvider);
    final isTelugu = prefs.isTelugu;

    return Scaffold(
      appBar: AppBar(
        title: Text(isTelugu ? 'సెట్టింగులు & బ్యాకప్' : 'Settings & Backup'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.store_outlined),
              title: Text(host.businessName.isEmpty
                  ? 'Chit Manager'
                  : host.businessName),
              subtitle: Text('${host.hostName} • ${host.mobile}'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(isTelugu ? 'ప్యూర్ బ్లాక్ డార్క్ మోడ్' : 'Pure Black AMOLED Dark'),
                  value: prefs.isDarkMode,
                  onChanged: (_) =>
                      ref.read(appPreferencesProvider.notifier).toggleTheme(),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(isTelugu ? 'తెలుగు భాష' : 'Telugu Language (తెలుగు)'),
                  value: prefs.isTelugu,
                  onChanged: (_) =>
                      ref.read(appPreferencesProvider.notifier).toggleLanguage(),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            isTelugu ? 'నివేదికలు & బ్యాకప్ (ఆఫ్‌లైన్)' : 'Reports & Offline Backup',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: Text(isTelugu ? 'JSON బ్యాకప్ ఎగుమతి' : 'Export JSON Backup'),
                  subtitle: Text(isTelugu
                      ? 'అన్ని రికార్డులను సేవ్ చేయండి'
                      : 'Copy full offline database backup'),
                  onTap: () => _exportBackup(context, isTelugu),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined),
                  title: Text(isTelugu ? 'JSON బ్యాకప్ పునరుద్ధరణ' : 'Restore JSON Backup'),
                  subtitle: Text(isTelugu
                      ? 'సేవ్ చేసిన బ్యాకప్ నుండి పునరుద్ధరించండి'
                      : 'Validate and restore from backup'),
                  onTap: () => _showRestoreDialog(context, isTelugu),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: Text(isTelugu ? 'వసూళ్ల CSV ఎగుమతి' : 'Export Collections CSV'),
                  subtitle: Text(isTelugu
                      ? 'ఎక్సెల్ కోసం CSV ఫార్మాట్'
                      : 'Excel-compatible collections report'),
                  onTap: () => _exportCsv(context, isTelugu),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
