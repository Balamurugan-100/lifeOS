import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/app.dart';
import 'package:lifeos_app/home/daily_priorities_service.dart';
import 'package:lifeos_app/home/home_screen.dart';
import 'package:lifeos_app/home/reflection_service.dart';
import 'package:lifeos_app/navigation/finance/mutual_funds_service.dart';
import 'package:lifeos_app/navigation/finance/salary_day_service.dart';
import 'package:lifeos_app/navigation/task_screen.dart';
import 'package:lifeos_app/sync/google_drive_sync_service.dart';
import 'package:lifeos_app/time/pomodoro_screen.dart';
import 'package:lifeos_storage/lifeos_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDriveTransport implements DriveBackupTransport {
  String? _email;
  final Map<String, String> files = {};

  @override
  String? get currentEmail => _email;

  @override
  Future<String?> signIn() async {
    _email = 'me@example.com';
    return _email;
  }

  @override
  Future<String?> trySilentSignIn() async => _email;

  @override
  Future<void> signOut() async {
    _email = null;
  }

  @override
  Future<void> uploadBackup(String fileName, String jsonContent) async {
    files[fileName] = jsonContent;
  }

  @override
  Future<String?> downloadBackup(String fileName) async => files[fileName];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomeScreen has 5 tabs (no Time tab)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final executor = openInMemoryExecutor();
    addTearDown(executor.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseExecutorProvider.overrideWith((ref) async => executor),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('nav-today')), findsOneWidget);
    expect(find.byKey(const Key('nav-tasks')), findsOneWidget);
    expect(find.byKey(const Key('nav-time')), findsNothing);
    expect(find.byKey(const Key('nav-habits')), findsOneWidget);
    expect(find.byKey(const Key('nav-finance')), findsOneWidget);
    expect(find.byKey(const Key('nav-more')), findsOneWidget);
  });

  testWidgets('TaskScreen removes inline timer bar and opens fullscreen Pomodoro',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final executor = openInMemoryExecutor();
    addTearDown(executor.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseExecutorProvider.overrideWith((ref) async => executor),
        ],
        child: const MaterialApp(home: TaskScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('time-tracking-bar')), findsNothing);
    expect(find.byKey(const Key('openPomodoroBtn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('openPomodoroBtn')));
    await tester.pumpAndSettle();

    expect(find.byType(PomodoroScreen), findsOneWidget);
    expect(find.byKey(const Key('pomo-countdown')), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Free Focus (No task)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pomo-play-pause-btn')));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
  });

  test('SalaryDayService prompts on/after salary day and clears once planned',
      () async {
    final service = SalaryDayService();
    await service.setSalaryDay(5);

    expect(await service.shouldPromptToday(DateTime(2026, 11, 4)), isFalse);
    expect(await service.shouldPromptToday(DateTime(2026, 11, 5)), isTrue);

    await service.markPlannedForMonth(DateTime(2026, 11, 5));
    expect(await service.shouldPromptToday(DateTime(2026, 11, 6)), isFalse);
    expect(await service.shouldPromptToday(DateTime(2026, 12, 5)), isTrue);

    // Edge case: salary day 31 clamps to Feb 28 on non-leap years.
    await service.setSalaryDay(31);
    expect(await service.shouldPromptToday(DateTime(2027, 2, 27)), isFalse);
    expect(await service.shouldPromptToday(DateTime(2027, 2, 28)), isTrue);
  });

  test('MutualFundsService logs monthly SIP idempotently and tracks returns',
      () async {
    final service = MutualFundsService();
    const holding = MutualFundHolding(
      id: 'mf1',
      name: 'Nifty 50 Index',
      category: 'Index',
      monthlySip: 5000,
      investedAmount: 50000,
      currentValue: 55000,
      sipDay: 5,
    );
    await service.upsert(holding);

    final feb = DateTime(2026, 2, 5);
    final afterFirst = await service.logMonthlySip(holding, feb);
    expect(afterFirst.investedAmount, 55000);
    expect(afterFirst.currentValue, 60000);
    expect(afterFirst.isSipLoggedFor(feb), isTrue);

    // Logging again in the same month is a no-op.
    final afterSecond = await service.logMonthlySip(afterFirst, feb);
    expect(afterSecond.investedAmount, 55000);
    expect(afterSecond.gain, 5000);
  });

  test('GoogleDriveSyncService backs up and restores across databases',
      () async {
    final fakeDrive = _FakeDriveTransport();
    final sourceExec = openInMemoryExecutor();
    addTearDown(sourceExec.close);

    final sourceContainer = ProviderContainer(
      overrides: [
        databaseExecutorProvider.overrideWith((ref) async => sourceExec),
        driveTransportProvider.overrideWithValue(fakeDrive),
      ],
    );
    addTearDown(sourceContainer.dispose);

    final taskRepo = await sourceContainer.read(taskRepositoryProvider.future);
    await taskRepo.add('Deep work session');

    final sync = sourceContainer.read(googleDriveSyncProvider.notifier);
    final signedIn = await sync.signIn();
    expect(signedIn, isTrue);
    expect(fakeDrive.files[GoogleDriveSyncService.backupFileName], isNotNull);

    // Restore into a fresh in-memory database.
    final targetExec = openInMemoryExecutor();
    addTearDown(targetExec.close);
    final targetContainer = ProviderContainer(
      overrides: [
        databaseExecutorProvider.overrideWith((ref) async => targetExec),
        driveTransportProvider.overrideWithValue(fakeDrive),
      ],
    );
    addTearDown(targetContainer.dispose);

    final targetSync = targetContainer.read(googleDriveSyncProvider.notifier);
    await targetSync.signIn();
    final restored = await targetSync.restoreFromDrive();
    expect(restored, isTrue);

    final targetTasks =
        await (await targetContainer.read(taskRepositoryProvider.future)).all();
    expect(targetTasks.any((t) => t.title == 'Deep work session'), isTrue);
  });

  testWidgets('HomeScreen switches to NavigationRail on desktop widths',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final executor = openInMemoryExecutor();
    addTearDown(executor.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseExecutorProvider.overrideWith((ref) async => executor),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  test('DailyPrioritiesNotifier enforces max 3 tasks', () async {
    final notifier = DailyPrioritiesNotifier();
    expect(await notifier.toggle('t1'), isTrue);
    expect(await notifier.toggle('t2'), isTrue);
    expect(await notifier.toggle('t3'), isTrue);
    expect(await notifier.toggle('t4'), isFalse);
    expect(notifier.state, ['t1', 't2', 't3']);
  });

  test('ReflectionService saves and loads today reflection', () async {
    final service = ReflectionService();
    await service.save(
      const DailyReflection(
        dateKey: '2026-11-29',
        energy: 4,
        win: 'Shipped LifeOS',
        tomorrowFocus: 'Review finances',
      ),
    );
    final all = await service.loadAll();
    expect(all, hasLength(1));
    expect(all.first.win, 'Shipped LifeOS');
  });
}
