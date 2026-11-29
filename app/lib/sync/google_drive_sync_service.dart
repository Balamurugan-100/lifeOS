import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Process;

import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart' as auth_io;
import 'package:http/http.dart' as http;
import 'package:lifeos_export/lifeos_export.dart';
import 'package:lifeos_finance/lifeos_finance.dart';
import 'package:lifeos_habits/lifeos_habits.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../navigation/finance/mutual_funds_service.dart';
import '../navigation/finance/salary_day_service.dart';
import '../notifications/notification_service.dart';
import '../theme/theme_controller.dart';

/// Abstraction over Google Drive backup transport so [GoogleDriveSyncService]
/// can be unit-tested without real Google Sign-In or network calls.
abstract class DriveBackupTransport {
  String? get currentEmail;
  Future<String?> signIn();
  Future<String?> trySilentSignIn();
  Future<void> signOut();
  Future<void> uploadBackup(String fileName, String jsonContent);
  Future<String?> downloadBackup(String fileName);
}

class DesktopOAuthConfigRequiredException implements Exception {
  const DesktopOAuthConfigRequiredException();
  @override
  String toString() =>
      'Enter your Google Cloud Desktop OAuth Client ID & Secret to connect on desktop.';
}

class GoogleDriveTransport implements DriveBackupTransport {
  GoogleDriveTransport({GoogleSignIn? googleSignIn})
      : _providedGoogleSignIn = googleSignIn;

  static const kDesktopClientIdKey = 'sync.drive.desktop_client_id';
  static const kDesktopClientSecretKey = 'sync.drive.desktop_client_secret';
  static const _kDesktopCredsKey = 'sync.drive.desktop_creds';

  final GoogleSignIn? _providedGoogleSignIn;
  GoogleSignIn? _lazyGoogleSignIn;
  auth_io.AuthClient? _desktopClient;
  String? _desktopEmail;

  static bool get isDesktopOAuthPlatform =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows);

  GoogleSignIn get _googleSignIn => _lazyGoogleSignIn ??=
      _providedGoogleSignIn ??
      GoogleSignIn(scopes: [drive.DriveApi.driveFileScope]);

  @override
  String? get currentEmail =>
      isDesktopOAuthPlatform ? _desktopEmail : _googleSignIn.currentUser?.email;

  static Future<void> saveDesktopOAuthConfig({
    required String clientId,
    required String clientSecret,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kDesktopClientIdKey, clientId.trim());
    await prefs.setString(kDesktopClientSecretKey, clientSecret.trim());
  }

  static Future<({String? clientId, String? clientSecret})>
      loadDesktopOAuthConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      clientId: prefs.getString(kDesktopClientIdKey),
      clientSecret: prefs.getString(kDesktopClientSecretKey),
    );
  }

  Future<void> _openBrowser(String url) async {
    if (Platform.isLinux) {
      await Process.run('xdg-open', [url]);
    } else if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', url]);
    }
  }

  @override
  Future<String?> signIn() async {
    if (isDesktopOAuthPlatform) {
      final cfg = await loadDesktopOAuthConfig();
      if (cfg.clientId == null ||
          cfg.clientId!.isEmpty ||
          cfg.clientSecret == null ||
          cfg.clientSecret!.isEmpty) {
        throw const DesktopOAuthConfigRequiredException();
      }
      final id = auth_io.ClientId(cfg.clientId!, cfg.clientSecret!);
      final client = await auth_io.clientViaUserConsent(
        id,
        [drive.DriveApi.driveFileScope],
        _openBrowser,
      );
      _desktopClient?.close();
      _desktopClient = client;
      await _saveDesktopCreds(client.credentials);
      _desktopEmail = await _fetchEmail(drive.DriveApi(client)) ?? 'Google Drive';
      return _desktopEmail;
    }

    final account = await _googleSignIn.signIn();
    return account?.email;
  }

  @override
  Future<String?> trySilentSignIn() async {
    if (isDesktopOAuthPlatform) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kDesktopCredsKey);
      final cfg = await loadDesktopOAuthConfig();
      if (raw == null ||
          cfg.clientId == null ||
          cfg.clientId!.isEmpty ||
          cfg.clientSecret == null ||
          cfg.clientSecret!.isEmpty) {
        return null;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final creds = auth_io.AccessCredentials.fromJson(map);
      final id = auth_io.ClientId(cfg.clientId!, cfg.clientSecret!);
      final client = auth_io.autoRefreshingClient(id, creds, http.Client());
      _desktopClient?.close();
      _desktopClient = client;
      _desktopEmail = await _fetchEmail(drive.DriveApi(client)) ?? 'Google Drive';
      return _desktopEmail;
    }

    final account = await _googleSignIn.signInSilently();
    return account?.email;
  }

  @override
  Future<void> signOut() async {
    if (isDesktopOAuthPlatform) {
      _desktopClient?.close();
      _desktopClient = null;
      _desktopEmail = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDesktopCredsKey);
      return;
    }
    await _googleSignIn.signOut();
  }

  Future<void> _saveDesktopCreds(auth_io.AccessCredentials creds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDesktopCredsKey, jsonEncode(creds.toJson()));
  }

  Future<String?> _fetchEmail(drive.DriveApi api) async {
    try {
      final about = await api.about.get($fields: 'user(emailAddress)');
      return about.user?.emailAddress;
    } catch (_) {
      return null;
    }
  }

  Future<drive.DriveApi> _driveApi() async {
    if (isDesktopOAuthPlatform) {
      if (_desktopClient == null) {
        await trySilentSignIn();
      }
      if (_desktopClient == null) {
        throw StateError('Not signed in to Google Drive');
      }
      return drive.DriveApi(_desktopClient!);
    }

    final client = await _googleSignIn.authenticatedClient();
    if (client == null) {
      throw StateError('Not signed in to Google Drive');
    }
    return drive.DriveApi(client);
  }

  Future<String?> _findFileId(drive.DriveApi api, String fileName) async {
    final res = await api.files.list(
      q: "name = '$fileName' and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name, modifiedTime)',
    );
    final files = res.files;
    if (files == null || files.isEmpty) return null;
    return files.first.id;
  }

  @override
  Future<void> uploadBackup(String fileName, String jsonContent) async {
    final api = await _driveApi();
    final bytes = utf8.encode(jsonContent);
    final media = drive.Media(Stream.value(bytes), bytes.length);
    final existingId = await _findFileId(api, fileName);

    if (existingId != null) {
      await api.files.update(
        drive.File()..name = fileName,
        existingId,
        uploadMedia: media,
      );
    } else {
      await api.files.create(
        drive.File()..name = fileName,
        uploadMedia: media,
      );
    }
  }

  @override
  Future<String?> downloadBackup(String fileName) async {
    final api = await _driveApi();
    final fileId = await _findFileId(api, fileName);
    if (fileId == null) return null;

    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    return utf8.decode(chunks);
  }
}

class GoogleDriveSyncState {
  const GoogleDriveSyncState({
    this.isSignedIn = false,
    this.email,
    this.autoSyncEnabled = true,
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastError,
  });

  final bool isSignedIn;
  final String? email;
  final bool autoSyncEnabled;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final String? lastError;

  GoogleDriveSyncState copyWith({
    bool? isSignedIn,
    String? email,
    bool? autoSyncEnabled,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearEmail = false,
    bool clearError = false,
  }) {
    return GoogleDriveSyncState(
      isSignedIn: isSignedIn ?? this.isSignedIn,
      email: clearEmail ? null : (email ?? this.email),
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final driveTransportProvider = Provider<DriveBackupTransport>(
  (ref) => GoogleDriveTransport(),
);

final googleDriveSyncProvider =
    StateNotifierProvider<GoogleDriveSyncService, GoogleDriveSyncState>((ref) {
  return GoogleDriveSyncService(
    ref: ref,
    transport: ref.watch(driveTransportProvider),
  );
});

class GoogleDriveSyncService extends StateNotifier<GoogleDriveSyncState> {
  GoogleDriveSyncService({
    required Ref ref,
    required DriveBackupTransport transport,
  })  : _ref = ref,
        _transport = transport,
        super(const GoogleDriveSyncState()) {
    _init();
  }

  static const backupFileName = 'lifeos-backup.json';
  static const _kAutoSyncKey = 'sync.drive.auto_enabled';
  static const _kLastSyncedKey = 'sync.drive.last_synced_at';
  static const _kEmailKey = 'sync.drive.email';

  final Ref _ref;
  final DriveBackupTransport _transport;
  Timer? _debounce;

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final auto = prefs.getBool(_kAutoSyncKey) ?? true;
    final lastStr = prefs.getString(_kLastSyncedKey);
    final savedEmail = prefs.getString(_kEmailKey);
    state = state.copyWith(
      autoSyncEnabled: auto,
      lastSyncedAt: lastStr != null ? DateTime.tryParse(lastStr) : null,
      email: savedEmail,
      isSignedIn: savedEmail != null,
    );

    if (savedEmail != null) {
      try {
        final silentEmail = await _transport.trySilentSignIn();
        if (silentEmail != null) {
          state = state.copyWith(isSignedIn: true, email: silentEmail);
        }
      } catch (_) {
        // Ignore silent sign-in failure on platforms without OAuth configured.
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<bool> signIn() async {
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final email = await _transport.signIn();
      if (email == null) {
        state = state.copyWith(isSyncing: false);
        return false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kEmailKey, email);
      state = state.copyWith(
        isSignedIn: true,
        email: email,
        isSyncing: false,
      );
      // Only upload automatically on first sign-in if no backup exists yet,
      // so signing in on a fresh device never overwrites an existing backup.
      final existing = await _transport.downloadBackup(backupFileName);
      if (existing == null) {
        await syncNow();
      }
      return true;
    } on DesktopOAuthConfigRequiredException catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: e.toString(),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: 'Google Sign-In failed: $e',
      );
      return false;
    }
  }

  Future<void> signOut() async {
    _debounce?.cancel();
    try {
      await _transport.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kEmailKey);
    state = state.copyWith(
      isSignedIn: false,
      clearEmail: true,
      clearError: true,
    );
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSyncKey, enabled);
    state = state.copyWith(autoSyncEnabled: enabled);
    if (enabled && state.isSignedIn) {
      scheduleAutoSync();
    }
  }

  void scheduleAutoSync({Duration delay = const Duration(seconds: 5)}) {
    if (!state.isSignedIn || !state.autoSyncEnabled) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      syncNow();
    });
  }

  Future<bool> syncNow() async {
    if (!state.isSignedIn || state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final tasks = await _ref.read(taskRepositoryProvider.future);
      final habits = await _ref.read(habitRepositoryProvider.future);
      final time = await _ref.read(timeRepositoryProvider.future);
      final finance = await _ref.read(financeRepositoryProvider.future);

      final exporter = LifeOSExporter(
        tasks: tasks,
        habits: habits,
        time: time,
        finance: finance,
      );
      final envelope = await exporter.buildEnvelope();
      final mfList = await MutualFundsService().loadAll();
      final salaryDay = await SalaryDayService().getSalaryDay();
      final prefs = await SharedPreferences.getInstance();
      envelope['extras'] = <String, dynamic>{
        'mutualFunds': [for (final mf in mfList) mf.toJson()],
        'salaryDay': salaryDay,
        'settings': <String, dynamic>{
          'themeMode': prefs.getString('lifeos_theme_mode'),
          'notificationSchedules': prefs.getString('notifications.schedules_v1'),
          'financePresets': prefs.getString('finance_custom_presets'),
          'salaryLastIncome': prefs.getDouble('finance.salary_last_income'),
          'salaryLastSavings': prefs.getDouble('finance.salary_last_savings'),
          'salaryLastPlannedMonth':
              prefs.getString('finance.salary_last_planned_month'),
          'reflections': prefs.getString('home.reflections_v1'),
          'weeklyReviews': prefs.getString('home.weekly_reviews_v1'),
        },
      };
      final json = const JsonEncoder.withIndent('  ').convert(envelope);

      await _transport.uploadBackup(backupFileName, json);
      final now = DateTime.now().toUtc();
      await prefs.setString(_kLastSyncedKey, now.toIso8601String());

      state = state.copyWith(
        isSyncing: false,
        lastSyncedAt: now,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: 'Sync failed: $e',
      );
      return false;
    }
  }

  Future<bool> restoreFromDrive() async {
    if (!state.isSignedIn || state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final raw = await _transport.downloadBackup(backupFileName);
      if (raw == null) {
        state = state.copyWith(
          isSyncing: false,
          lastError: 'No backup file found on Google Drive yet.',
        );
        return false;
      }

      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      final domains = envelope['domains'] as Map<String, dynamic>? ?? {};

      await _restoreTasks(domains['tasks'] as Map<String, dynamic>?);
      await _restoreHabits(domains['habits'] as Map<String, dynamic>?);
      await _restoreFinance(domains['finance'] as Map<String, dynamic>?);
      await _restoreExtras(envelope['extras'] as Map<String, dynamic>?);

      state = state.copyWith(isSyncing: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: 'Restore failed: $e',
      );
      return false;
    }
  }

  Future<void> _restoreTasks(Map<String, dynamic>? data) async {
    if (data == null) return;
    final db = await _ref.read(taskDatabaseProvider.future);
    final taskList = (data['tasks'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final sessions = (data['timeSessions'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    await db.transaction(() async {
      for (final t in taskList) {
        final createdAt = DateTime.parse(t['createdAt'] as String);
        final updatedAt = DateTime.parse(t['updatedAt'] as String);
        await db.into(db.tasks).insert(
              TasksCompanion.insert(
                id: t['id'] as String,
                title: t['title'] as String,
                status: t['status'] as String? ?? 'outstanding',
                dueDate: Value(t['dueDate'] != null ? DateTime.parse(t['dueDate'] as String) : null),
                position: t['position'] as int? ?? 0,
                priority: Value(t['priority'] as String? ?? 'medium'),
                category: Value(t['category'] as String?),
                repeatInterval: Value(t['repeat'] as String? ?? 'none'),
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      for (final s in sessions) {
        final startedAt = DateTime.parse(s['startedAt'] as String);
        await db.into(db.timeSessions).insert(
              TimeSessionsCompanion.insert(
                id: s['id'] as String,
                taskId: s['taskId'] as String,
                startedAt: startedAt,
                endedAt: Value(s['endedAt'] != null ? DateTime.parse(s['endedAt'] as String) : null),
                durationSeconds: Value(s['durationSeconds'] as int? ?? 0),
                isPomodoro: Value(s['isPomodoro'] as bool? ?? false),
                createdAt: startedAt,
                updatedAt: startedAt,
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    });
  }

  Future<void> _restoreHabits(Map<String, dynamic>? data) async {
    if (data == null) return;
    final db = await _ref.read(habitDatabaseProvider.future);
    final habits = (data['habits'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final entries = (data['entries'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    await db.transaction(() async {
      for (final h in habits) {
        final sched = h['schedule'] as Map<String, dynamic>? ?? const {};
        final weekdays = (sched['weekdays'] as List?)?.cast<int>();
        final createdAt = DateTime.parse(h['createdAt'] as String);
        final updatedAt = DateTime.parse(h['updatedAt'] as String);
        await db.into(db.habits).insert(
              HabitsCompanion.insert(
                id: h['id'] as String,
                name: h['name'] as String,
                scheduleType: sched['type'] as String? ?? 'daily',
                daysOfWeek: Value(weekdays?.join(',')),
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      for (final e in entries) {
        final date = DateTime.parse(e['date'] as String);
        final completedAt = DateTime.parse(e['completedAt'] as String);
        await db.into(db.habitEntries).insert(
              HabitEntriesCompanion.insert(
                id: e['id'] as String,
                habitId: e['habitId'] as String,
                date: date,
                completedAt: completedAt,
                createdAt: completedAt,
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    });
  }

  Future<void> _restoreFinance(Map<String, dynamic>? data) async {
    if (data == null) return;
    final db = await _ref.read(financeDatabaseProvider.future);
    final accounts = (data['accounts'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final txs = (data['transactions'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final budgets = (data['budgets'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    await db.transaction(() async {
      for (final a in accounts) {
        await db.into(db.accounts).insert(
              AccountsCompanion.insert(
                id: a['id'] as String,
                name: a['name'] as String,
                type: a['type'] as String,
                currencySymbol: Value(a['currencySymbol'] as String? ?? '₹'),
                initialBalance: Value((a['initialBalance'] as num?)?.toDouble() ?? 0.0),
                isArchived: Value(a['isArchived'] as bool? ?? false),
                lastReconciledAt: Value(
                  a['lastReconciledAt'] != null
                      ? DateTime.parse(a['lastReconciledAt'] as String)
                      : null,
                ),
                createdAt: DateTime.parse(a['createdAt'] as String),
                updatedAt: DateTime.parse(a['updatedAt'] as String),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      for (final tx in txs) {
        await db.into(db.financeTransactions).insert(
              FinanceTransactionsCompanion.insert(
                id: tx['id'] as String,
                accountId: tx['accountId'] as String,
                toAccountId: Value(tx['toAccountId'] as String?),
                type: tx['type'] as String,
                categoryId: tx['categoryId'] as String,
                amount: (tx['amount'] as num).toDouble(),
                date: DateTime.parse(tx['date'] as String),
                note: Value(tx['note'] as String?),
                isReconciliationAdjustment:
                    Value(tx['isReconciliationAdjustment'] as bool? ?? false),
                createdAt: DateTime.parse(tx['createdAt'] as String),
                updatedAt: DateTime.parse(tx['updatedAt'] as String),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      for (final b in budgets) {
        await db.into(db.categoryBudgets).insert(
              CategoryBudgetsCompanion.insert(
                id: b['id'] as String,
                categoryId: b['categoryId'] as String,
                monthlyLimit: (b['monthlyLimit'] as num).toDouble(),
                createdAt: DateTime.parse(b['createdAt'] as String),
                updatedAt: DateTime.parse(b['updatedAt'] as String),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    });
  }

  Future<void> _restoreExtras(Map<String, dynamic>? extras) async {
    if (extras == null) return;
    final mfRaw = extras['mutualFunds'] as List?;
    if (mfRaw != null) {
      final service = MutualFundsService();
      for (final item in mfRaw.cast<Map<String, dynamic>>()) {
        await service.upsert(MutualFundHolding.fromJson(item));
      }
    }
    final salaryDay = extras['salaryDay'] as int?;
    if (salaryDay != null) {
      await SalaryDayService().setSalaryDay(salaryDay);
    }
    final settings = extras['settings'] as Map<String, dynamic>?;
    if (settings != null) {
      final prefs = await SharedPreferences.getInstance();
      final theme = settings['themeMode'] as String?;
      if (theme != null) {
        await prefs.setString('lifeos_theme_mode', theme);
        final mode = switch (theme) {
          'dark' => ThemeMode.dark,
          'light' => ThemeMode.light,
          _ => ThemeMode.system,
        };
        await _ref.read(themeModeProvider.notifier).setThemeMode(mode);
      }
      final schedules = settings['notificationSchedules'] as String?;
      if (schedules != null) {
        await prefs.setString('notifications.schedules_v1', schedules);
        await NotificationService().initialize();
      }
      final presets = settings['financePresets'] as String?;
      if (presets != null) {
        await prefs.setString('finance_custom_presets', presets);
      }
      final lastIncome = (settings['salaryLastIncome'] as num?)?.toDouble();
      if (lastIncome != null) {
        await prefs.setDouble('finance.salary_last_income', lastIncome);
      }
      final lastSavings = (settings['salaryLastSavings'] as num?)?.toDouble();
      if (lastSavings != null) {
        await prefs.setDouble('finance.salary_last_savings', lastSavings);
      }
      final lastPlanned = settings['salaryLastPlannedMonth'] as String?;
      if (lastPlanned != null) {
        await prefs.setString('finance.salary_last_planned_month', lastPlanned);
      }
      final reflections = settings['reflections'] as String?;
      if (reflections != null) {
        await prefs.setString('home.reflections_v1', reflections);
      }
      final weeklyReviews = settings['weeklyReviews'] as String?;
      if (weeklyReviews != null) {
        await prefs.setString('home.weekly_reviews_v1', weeklyReviews);
      }
    }
  }
}
