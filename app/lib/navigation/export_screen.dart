import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_export/lifeos_export.dart';
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../home/home_controller.dart';
import '../home/insights_section.dart';
import '../sync/google_drive_sync_service.dart';
import '../theme/theme_controller.dart';
import '../time/time_providers.dart';

/// One-tap portable export (FR-013): builds the JSON envelope from every
/// enabled domain or Daily Digest (per day) and offers it through the device share sheet.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  DateTime _selectedDate = DateTime.now();
  bool _dailyAsMarkdown = true;

  Future<LifeOSExporter> _buildExporter() async {
    final tasks = await ref.read(taskRepositoryProvider.future);
    final habits = await ref.read(habitRepositoryProvider.future);
    final finance = await ref.read(financeRepositoryProvider.future);
    final time = await ref.read(timeRepositoryProvider.future);

    return LifeOSExporter(
      tasks: tasks,
      habits: habits,
      finance: finance,
      time: time,
    );
  }

  Future<void> _exportFullBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final exporter = await _buildExporter();
      final temp = await getTemporaryDirectory();
      final target = File('${temp.path}/lifeos-full-export.json');
      await exporter.writeTo(target);

      messenger.showSnackBar(
        SnackBar(
          content: Text('Full backup written to ${target.path}'),
          backgroundColor: LifeOSPalette.teal,
        ),
      );
      await shareExportFile(target);
    } on ExportException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export failed — please retry: $error'),
          backgroundColor: LifeOSPalette.rust,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export error: $e'),
          backgroundColor: LifeOSPalette.rust,
        ),
      );
    }
  }

  Future<void> _exportDailyDigest(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final exporter = await _buildExporter();
      final temp = await getTemporaryDirectory();
      final dateStr =
          '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
      final ext = _dailyAsMarkdown ? 'md' : 'json';
      final target = File('${temp.path}/lifeos-daily-$dateStr.$ext');

      await exporter.writeDailyExportTo(
        _selectedDate,
        target,
        asMarkdown: _dailyAsMarkdown,
      );

      messenger.showSnackBar(
        SnackBar(
          content: Text('Daily digest ($ext) saved to ${target.path}'),
          backgroundColor: LifeOSPalette.sage,
        ),
      );
      await shareExportFile(target);
    } on ExportException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Daily export failed: $error'),
          backgroundColor: LifeOSPalette.rust,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export error: $e'),
          backgroundColor: LifeOSPalette.rust,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateStr =
        '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
    final driveState = ref.watch(googleDriveSyncProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Export & Data Privacy',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Section 1: Daily Digest Export
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? LifeOSPalette.borderDark : Colors.grey.shade300,
              ),
            ),
            color: isDark ? LifeOSPalette.surfaceCard : Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: LifeOSPalette.sage.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.today,
                            color: LifeOSPalette.sage, size: 24),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Digest Export',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Export single-day logs & summaries',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Generates a comprehensive summary of mood, habits completed, accomplished tasks, focus minutes, transactions, and notes for the selected date.',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setState(() => _selectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_month, size: 18),
                          label: Text(
                            'Date: $dateStr',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'Format:',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 12),
                      ChoiceChip(
                        label: const Text('Markdown (.md)'),
                        selected: _dailyAsMarkdown,
                        selectedColor: LifeOSPalette.sage.withValues(alpha: 0.25),
                        labelStyle: TextStyle(
                          color: _dailyAsMarkdown
                              ? LifeOSPalette.sage
                              : (isDark ? Colors.white70 : Colors.black87),
                          fontWeight: _dailyAsMarkdown
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (val) {
                          if (val) setState(() => _dailyAsMarkdown = true);
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('JSON (.json)'),
                        selected: !_dailyAsMarkdown,
                        selectedColor: LifeOSPalette.teal.withValues(alpha: 0.25),
                        labelStyle: TextStyle(
                          color: !_dailyAsMarkdown
                              ? LifeOSPalette.teal
                              : (isDark ? Colors.white70 : Colors.black87),
                          fontWeight: !_dailyAsMarkdown
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (val) {
                          if (val) setState(() => _dailyAsMarkdown = false);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('exportDailyButton'),
                      onPressed: () => _exportDailyDigest(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: LifeOSPalette.sage,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.share, size: 20),
                      label: Text(
                        'Export $dateStr Digest (${_dailyAsMarkdown ? 'Markdown' : 'JSON'})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section 2: Full System Backup (FR-013)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? LifeOSPalette.borderDark : Colors.grey.shade300,
              ),
            ),
            color: isDark ? LifeOSPalette.surfaceCard : Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: LifeOSPalette.teal.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.cloud_download,
                            color: LifeOSPalette.teal, size: 24),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Full LifeOS Backup',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Portable JSON archive of all 7 domains',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Creates one single portable JSON file containing every task, habit, transaction, journal entry, focus session, OKR goal, and markdown note on this device.',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('exportNow'),
                      onPressed: () => _exportFullBackup(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: LifeOSPalette.teal,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.ios_share, size: 20),
                      label: const Text(
                        'Export & Share Full Backup',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _buildGoogleDriveCard(context, driveState, isDark),
        ],
      ),
    );
  }

  Widget _buildGoogleDriveCard(
    BuildContext context,
    GoogleDriveSyncState driveState,
    bool isDark,
  ) {
    final notifier = ref.read(googleDriveSyncProvider.notifier);
    final lastSynced = driveState.lastSyncedAt?.toLocal();
    final lastSyncedLabel = lastSynced == null
        ? 'Not synced yet'
        : 'Last synced: ${lastSynced.year}-${lastSynced.month.toString().padLeft(2, '0')}-${lastSynced.day.toString().padLeft(2, '0')} '
            '${lastSynced.hour.toString().padLeft(2, '0')}:${lastSynced.minute.toString().padLeft(2, '0')}';

    return Card(
      key: const Key('google-drive-sync-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isDark ? LifeOSPalette.borderDark : Colors.grey.shade300,
        ),
      ),
      color: isDark ? LifeOSPalette.surfaceCard : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: LifeOSPalette.slate.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.cloud_sync_rounded,
                    color: LifeOSPalette.slate,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Google Drive Auto-Sync',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        driveState.isSignedIn
                            ? (driveState.email ?? 'Connected')
                            : 'Automatic personal backup & restore',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                if (driveState.isSyncing)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (driveState.lastError != null) ...[
              const SizedBox(height: 12),
              Text(
                driveState.lastError!,
                style: const TextStyle(fontSize: 12, color: LifeOSPalette.rust),
              ),
            ],
            const SizedBox(height: 14),
            if (!driveState.isSignedIn)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('driveSignInBtn'),
                  onPressed: driveState.isSyncing
                      ? null
                      : () => _handleDriveConnect(context, notifier),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Connect Google Drive'),
                ),
              )
            else ...[
              Text(
                lastSyncedLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                key: const Key('driveAutoSyncSwitch'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-backup on app pause',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                value: driveState.autoSyncEnabled,
                onChanged: (val) => notifier.setAutoSyncEnabled(val),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('driveSyncNowBtn'),
                      onPressed: driveState.isSyncing
                          ? null
                          : () async {
                              final ok = await notifier.syncNow();
                              if (context.mounted && ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Backed up to Google Drive'),
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: const Text('Sync Now'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('driveRestoreBtn'),
                      onPressed: driveState.isSyncing
                          ? null
                          : () async {
                              final ok = await notifier.restoreFromDrive();
                              if (ok) {
                                invalidateTime(ref);
                                ref.invalidate(taskListProvider);
                                ref.invalidate(summariesProvider);
                                ref.invalidate(allDomainInsightsProvider);
                              }
                              if (context.mounted && ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Restored backup from Google Drive'),
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.cloud_download_outlined, size: 18),
                      label: const Text('Restore'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('driveSignOutBtn'),
                  onPressed: driveState.isSyncing ? null : () => notifier.signOut(),
                  child: const Text('Disconnect'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _handleDriveConnect(
    BuildContext context,
    GoogleDriveSyncService notifier,
  ) async {
    if (GoogleDriveTransport.isDesktopOAuthPlatform) {
      final cfg = await GoogleDriveTransport.loadDesktopOAuthConfig();
      if (cfg.clientId == null ||
          cfg.clientId!.isEmpty ||
          cfg.clientSecret == null ||
          cfg.clientSecret!.isEmpty) {
        if (!context.mounted) return;
        final saved = await _showDesktopOAuthDialog(context);
        if (!saved) return;
      }
    }
    await notifier.signIn();
  }

  Future<bool> _showDesktopOAuthDialog(BuildContext context) async {
    final idCtrl = TextEditingController();
    final secretCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desktop Google Drive Setup'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '1. Open Google Cloud Console → APIs & Services → Credentials\n'
                '2. Enable Google Drive API & create an OAuth Client ID (Desktop app)\n'
                '3. Paste the Client ID & Secret below (saved locally):',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: idCtrl,
                decoration: const InputDecoration(
                  labelText: 'Client ID',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: secretCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Client Secret',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save & Sign In'),
          ),
        ],
      ),
    );
    if (ok == true &&
        idCtrl.text.trim().isNotEmpty &&
        secretCtrl.text.trim().isNotEmpty) {
      await GoogleDriveTransport.saveDesktopOAuthConfig(
        clientId: idCtrl.text,
        clientSecret: secretCtrl.text,
      );
      idCtrl.dispose();
      secretCtrl.dispose();
      return true;
    }
    idCtrl.dispose();
    secretCtrl.dispose();
    return false;
  }
}