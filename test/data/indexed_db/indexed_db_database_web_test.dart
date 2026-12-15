@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/data/indexed_db/indexed_db_database_contract.dart';
import 'package:or_app/data/indexed_db/indexed_db_database_web.dart';
import 'package:or_app/data/indexed_db/indexed_db_schema.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';

void main() {
  test(
    'bounded reads use the existing primary key and training date index',
    () async {
      final database = await createIndexedDbDatabase();
      final reader = database as IndexedDbRangeReader;
      const daily = IndexedDbStoreNames.dailyAggregateRecords;
      const training = IndexedDbStoreNames.trainingRecords;
      const dates = ['1901-01-01', '1901-01-02', '1901-01-03'];
      try {
        for (final date in dates) {
          await database.put(daily, {'operationDate': date});
          await database.put(training, {
            'id': 'range-test:$date',
            'localDate': date,
          });
        }
        expect(await reader.readRange(daily, dates[1], dates[2]), [
          {'operationDate': dates[1]},
          {'operationDate': dates[2]},
        ]);
        final rows = await reader.readRange(
          training,
          dates[1],
          dates[1],
          indexName: IndexedDbIndexNames.byLocalDate,
        );
        expect(rows.map((row) => row['id']), ['range-test:${dates[1]}']);
      } finally {
        for (final date in dates) {
          await database.deleteById(daily, date);
          await database.deleteById(training, 'range-test:$date');
        }
      }
    },
  );

  test('action failure does not leak the transaction abort event', () async {
    final database = await createIndexedDbDatabase();
    final expected = StateError('controlled action failure');

    await expectLater(
      database.runTransaction<void>(
        storeNames: const [IndexedDbStoreNames.operationState],
        mode: IndexedDbTransactionMode.readOnly,
        action: (_) async => throw expected,
      ),
      throwsA(same(expected)),
    );

    // Let the browser deliver the transaction's asynchronous abort event.
    // Before the fix this escapes as an uncaught raw Event(type: abort).
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
}
