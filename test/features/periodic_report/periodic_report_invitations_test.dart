import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/training_exercise.dart';
import 'package:or_app/core/models/training_session.dart';
import 'package:or_app/core/models/training_set.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/periodic_report/models/periodic_report.dart';
import 'package:or_app/features/periodic_report/pages/periodic_report_page.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_invitations.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_service.dart';
import 'package:or_app/features/report_sync/models/report_sync_envelope.dart';
import 'package:or_app/features/report_sync/services/report_sync_canonical_service.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  Future<List<PeriodicReportRequirement>> resolve(
    String operationDate,
    DateTime now, {
    Set<String> saved = const {},
  }) => outstandingPeriodicReports(
    operationDate: OperationLocalDate.parse(operationDate),
    now: now,
    reportExists: (id) async => saved.contains(id),
    hasSource: (_, _, _) async => true,
  );

  test(
    'canonical sources exclude empty periods and accept partial imports',
    () async {
      final database = _PeriodDatabase();
      final container = AppRepositoryContainer.indexedDb(database);
      final date = OperationLocalDate.parse('2026-12-15');
      await container.operationState.createInitial(date);
      final service = PeriodicReportService(container: container);
      Future<Iterable<String>> outstanding() async =>
          (await outstandingPeriodicReports(
            operationDate: date,
            now: DateTime.parse('2026-12-15T12:00:00+09:00'),
            reportExists: (id) async =>
                await container.periodicReports.read(id) != null,
            hasSource: service.hasInvitationSource,
          )).map((item) => item.period.id);

      _daily(database, '2026-11-01');
      _daily(database, '2025-11-02', weight: 72);
      _daily(database, '2026-12-15', weight: 74);
      expect(await outstanding(), isEmpty);
      expect(
        await service.hasInvitationSource(
          PeriodicReportType.monthly,
          DateTime.utc(2026, 12),
          date.asUtcDate,
        ),
        isFalse,
      );
      expect(database.ranges, [
        ('2026-12-07', '2026-12-13'),
        ('2026-12-07', '2026-12-13'),
        ('2026-11-01', '2026-11-30'),
        ('2026-11-01', '2026-11-30'),
      ]);

      // Even a previously saved monthly report can contain empty package facts.
      await _saveReport(service, container, DateTime(2025, 10, 1));
      expect(await outstanding(), isEmpty);
      await _saveReport(service, container, DateTime(2025, 11, 1));
      _daily(database, '2026-11-30', weight: 73);
      _daily(database, '2026-12-07', weight: 74);
      expect(await outstanding(), [
        'weekly:2026-12-07',
        'monthly:2026-11',
        'yearly:2025',
      ]);
    },
  );

  test(
    'uses canonical JST and operation date boundaries independently',
    () async {
      for (final (end, start, expected) in [
        ('2026-02-28', '2026-03-01', 'monthly:2026-02'),
        ('2024-02-29', '2024-03-01', 'monthly:2024-02'),
        ('2026-11-30', '2026-12-01', 'monthly:2026-11'),
        ('2026-12-31', '2027-01-01', 'monthly:2026-12'),
      ]) {
        final boundary = DateTime.parse('${start}T00:00:00+09:00');
        String month(List<PeriodicReportRequirement> requirements) =>
            requirements
                .singleWhere((item) => item.type == PeriodicReportType.monthly)
                .period
                .id;
        expect(month(await resolve(end, boundary)), isNot(expected));
        expect(
          month(
            await resolve(
              start,
              boundary.subtract(const Duration(milliseconds: 1)),
            ),
          ),
          isNot(expected),
        );
        expect(month(await resolve(start, boundary)), expected);
      }
      final dec15 = DateTime.parse('2026-12-15T12:00:00+09:00');
      final missing = await resolve('2026-12-15', dec15);
      expect(missing.map((item) => item.period.id), [
        'weekly:2026-12-07',
        'monthly:2026-11',
        'yearly:2025',
      ]);
      final existing = await resolve(
        '2026-12-15',
        dec15,
        saved: {'monthly:2026-11'},
      );
      expect(existing.map((item) => item.period.id), [
        'weekly:2026-12-07',
        'yearly:2025',
      ]);
      final rollover = await resolve(
        '2027-01-04',
        DateTime.parse('2027-01-04T12:00:00+09:00'),
      );
      expect(rollover.map((item) => item.period.id), [
        'weekly:2026-12-28',
        'monthly:2026-12',
        'yearly:2026',
      ]);
    },
  );

  test(
    'a formal training-only day qualifies within its exact completed period',
    () async {
      final database = _PeriodDatabase();
      final container = AppRepositoryContainer.indexedDb(database);
      final service = PeriodicReportService(container: container);
      await container.training.saveNew(
        TrainingSession(
          date: '2026-11-30T10:00:00.000',
          memo: '',
          exercises: [
            TrainingExercise(
              exerciseName: 'BenchPress',
              order: 1,
              sets: [const TrainingSet(setNo: 1, weight: 80, reps: 8)],
            ),
          ],
        ),
      );
      final operationDate = DateTime.utc(2026, 12, 15);
      expect(
        await service.hasInvitationSource(
          PeriodicReportType.monthly,
          DateTime.utc(2026, 11),
          operationDate,
        ),
        isTrue,
      );
      expect(
        await service.hasInvitationSource(
          PeriodicReportType.yearly,
          DateTime.utc(2025),
          operationDate,
        ),
        isFalse,
      );
      expect(
        await service.hasInvitationSource(
          PeriodicReportType.weekly,
          DateTime.utc(2026, 12, 7),
          operationDate,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'foreground invitation retries repository failure, routes November, and deduplicates',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final database = FakeIndexedDbDatabase();
      final container = AppRepositoryContainer.indexedDb(database);
      final date = OperationLocalDate.parse('2026-12-15');
      await container.operationState.createInitial(date);
      AppRepositoryRegistry.install(container);
      addTearDown(AppRepositoryRegistry.resetForTesting);
      final now = DateTime.parse('2026-12-15T12:00:00+09:00');
      const monthlyId = 'monthly:2026-11';
      _daily(database, '2026-11-30', weight: 73);
      final session = <String>{};
      final ready = ValueNotifier(false);
      addTearDown(ready.dispose);
      database.seed(IndexedDbStoreNames.periodicReportRecords, monthlyId, {
        'id': monthlyId,
      });

      Widget dashboard(Key key, Set<String> presented) => MaterialApp(
        home: PeriodicReportInvitations(
          key: key,
          dashboardReady: ready,
          presentedThisSession: presented,
          clock: () => now,
          child: const Scaffold(body: Text('DASHBOARD FIXTURE')),
        ),
      );
      await tester.pumpWidget(dashboard(const ValueKey(1), session));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      expect(session, isEmpty);
      ready.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      await database.deleteById(
        IndexedDbStoreNames.periodicReportRecords,
        monthlyId,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsOneWidget);
      expect(session, {monthlyId});
      expect(await container.periodicReports.read(monthlyId), isNull);
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();
      final page = tester.widget<PeriodicReportPage>(
        find.byType(PeriodicReportPage),
      );
      expect(page.initialType, PeriodicReportType.monthly);
      expect(
        page.initialAnchor?.toIso8601String().substring(0, 10),
        '2026-11-01',
      );
      expect(await container.periodicReports.read(monthlyId), isNull);
      Navigator.of(tester.element(find.byType(PeriodicReportPage))).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(dashboard(const ValueKey(2), session));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      final newSession = <String>{};
      await tester.pumpWidget(dashboard(const ValueKey(3), newSession));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsOneWidget);
      await tester.tap(find.text('NO'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      expect(newSession, {monthlyId});
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'failed readback leaves November outstanding; verified import resolves only November',
    () async {
      final database = FakeIndexedDbDatabase();
      final container = AppRepositoryContainer.indexedDb(database);
      final date = OperationLocalDate.parse('2026-12-15');
      await container.operationState.createInitial(date);
      final now = DateTime.parse('2026-12-15T12:00:00+09:00');
      final service = PeriodicReportService(
        container: container,
        clock: () => DateTime.utc(2026, 12, 1),
      );
      _daily(database, '2026-11-30', weight: 73);
      _daily(database, '2026-12-07', weight: 74);
      _daily(database, '2025-11-02', weight: 72);
      await _saveReport(service, container, DateTime(2025, 11, 1));
      final anchor = DateTime(2026, 11, 1);
      final preview = await _monthlyPreview(service, container, anchor);
      final source = preview.facts;
      expect(source.availableDailyCount, 1);
      expect(source.missingDailyDates, hasLength(29));
      Future<List<String>> outstanding() async =>
          (await outstandingPeriodicReports(
            operationDate: date,
            now: now,
            reportExists: (id) async =>
                await container.periodicReports.read(id) != null,
            hasSource: service.hasInvitationSource,
          )).map((item) => item.period.id).toList();
      expect(await outstanding(), contains(source.periodId));
      database.failNextPutForStore = IndexedDbStoreNames.periodicReportRecords;
      await expectLater(service.apply(preview), throwsStateError);
      expect(await outstanding(), contains(source.periodId));
      database.failNextReadAfterPutForStore =
          IndexedDbStoreNames.periodicReportRecords;
      await expectLater(service.apply(preview), throwsStateError);
      expect(await outstanding(), contains(source.periodId));
      final saved = await service.apply(preview);
      expect(saved.id, 'monthly:2026-11');
      expect(
        (await container.periodicReports.read(saved.id))?.responseDigest,
        saved.responseDigest,
      );
      expect(await outstanding(), ['weekly:2026-12-07', 'yearly:2025']);
    },
  );
}

void _daily(FakeIndexedDbDatabase database, String date, {double? weight}) {
  database.seed(IndexedDbStoreNames.dailyAggregateRecords, date, {
    'operationDate': date,
    'sourceType': weight == null ? 'records' : 'legacyDns',
    'weightKg': weight,
    'hydrationMl': 0,
    'estimatedExpenditureKcal': 2000,
  });
}

Future<void> _saveReport(
  PeriodicReportService service,
  AppRepositoryContainer container,
  DateTime month,
) async {
  await service.apply(await _monthlyPreview(service, container, month));
}

Future<PeriodicReportPreview> _monthlyPreview(
  PeriodicReportService service,
  AppRepositoryContainer container,
  DateTime month,
) async {
  final source = (await service.prepare(
    type: PeriodicReportType.monthly,
    anchor: month,
  )).facts;
  final response = container.reportSyncCodec.create(
    direction: ReportSyncDirection.response,
    schemaVersion: ReportSyncEnvelope.importSchemaVersion2,
    exchangeType: ReportSyncExchangeType.periodicReport,
    exchangeId: 'fixture:${source.periodId}',
    operationDate: source.endDate,
    createdAt: DateTime.utc(2026, 12, 15),
    payload: {
      'operationDate': source.endDate,
      'periodId': source.periodId,
      'reportType': source.reportType.stableId,
      'sourceDigest': ReportSyncCanonicalService.digest(source.toJson()),
      'analysis': PeriodicReportPayloadExample.analysis,
    },
  );
  return service.preview(
    type: PeriodicReportType.monthly,
    anchor: month,
    rawResponse: container.reportSyncCodec.encode(response),
  );
}

class _PeriodDatabase extends FakeIndexedDbDatabase {
  final ranges = <(String, String)>[];

  @override
  Future<List<Map<String, Object?>>> readRange(
    String storeName,
    String startKey,
    String endKey, {
    String? indexName,
  }) {
    ranges.add((startKey, endKey));
    return super.readRange(storeName, startKey, endKey, indexName: indexName);
  }
}
