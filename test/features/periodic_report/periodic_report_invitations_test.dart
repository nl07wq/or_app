import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/periodic_report/models/periodic_report.dart';
import 'package:or_app/features/periodic_report/pages/periodic_report_page.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_invitations.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_service.dart';
import 'package:or_app/features/report_sync/models/report_sync_envelope.dart';
import 'package:or_app/features/report_sync/services/report_sync_canonical_service.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      final reqs = await resolve(date.value, now);
      SharedPreferences.setMockInitialValues({});
      final history = PeriodicReportInvitationHistory(
        await SharedPreferences.getInstance(),
      );
      await history.markPresented(reqs.first);
      await history.markPresented(reqs.last);
      final monthly = reqs[1];
      final ready = ValueNotifier(false);
      addTearDown(ready.dispose);
      expect(history.wasPresented(monthly), isFalse);
      database.seed(
        IndexedDbStoreNames.periodicReportRecords,
        monthly.period.id,
        {'id': monthly.period.id},
      );

      Widget dashboard(Key key) => MaterialApp(
        home: PeriodicReportInvitations(
          key: key,
          dashboardReady: ready,
          clock: () => now,
          child: const Scaffold(body: Text('DASHBOARD FIXTURE')),
        ),
      );
      await tester.pumpWidget(dashboard(const ValueKey(1)));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      expect(history.wasPresented(monthly), isFalse);
      ready.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
      await database.deleteById(
        IndexedDbStoreNames.periodicReportRecords,
        monthly.period.id,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsOneWidget);
      expect(history.wasPresented(monthly), isTrue);
      expect(await container.periodicReports.read(monthly.period.id), isNull);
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
      expect(await container.periodicReports.read(monthly.period.id), isNull);
      Navigator.of(tester.element(find.byType(PeriodicReportPage))).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(dashboard(const ValueKey(2)));
      await tester.pumpAndSettle();
      expect(find.text('CREATE MONTHLY REPORT'), findsNothing);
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
      final anchor = DateTime(2026, 11, 1);
      final prepared = await service.prepare(
        type: PeriodicReportType.monthly,
        anchor: anchor,
      );
      // Missing source days are represented by the existing report contract.
      expect(prepared.facts.availableDailyCount, 0);
      expect(prepared.facts.missingDailyDates, hasLength(30));
      final source = prepared.facts;
      final response = container.reportSyncCodec.create(
        direction: ReportSyncDirection.response,
        schemaVersion: ReportSyncEnvelope.importSchemaVersion2,
        exchangeType: ReportSyncExchangeType.periodicReport,
        exchangeId: 'november-fixture',
        operationDate: source.endDate,
        createdAt: now.toUtc(),
        payload: {
          'operationDate': source.endDate,
          'periodId': source.periodId,
          'reportType': source.reportType.stableId,
          'sourceDigest': ReportSyncCanonicalService.digest(source.toJson()),
          'analysis': PeriodicReportPayloadExample.analysis,
        },
      );
      final preview = await service.preview(
        type: PeriodicReportType.monthly,
        anchor: anchor,
        rawResponse: container.reportSyncCodec.encode(response),
      );
      Future<List<String>> outstanding() async =>
          (await outstandingPeriodicReports(
            operationDate: date,
            now: now,
            reportExists: (id) async =>
                await container.periodicReports.read(id) != null,
          )).map((item) => item.period.id).toList();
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
