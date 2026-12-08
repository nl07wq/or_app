import '../../../data/indexed_db/indexed_db_database_contract.dart';
import '../../../data/indexed_db/indexed_db_store_names.dart';
import '../models/custom_training_equipment.dart';
import '../models/equipment.dart';
import '../models/active_training_draft.dart';
import '../models/persisted_training_record.dart';
import '../services/equipment_catalog.dart';
import '../services/training_master_identity.dart';
import 'custom_training_exercise_id_generator.dart';

class IndexedDbCustomTrainingEquipmentRepository {
  const IndexedDbCustomTrainingEquipmentRepository(this.database);

  final IndexedDbDatabase database;
  static const _store = IndexedDbStoreNames.customTrainingEquipment;

  Future<List<CustomTrainingEquipment>> findAll() async =>
      (await database.findAll(
        _store,
      )).map(CustomTrainingEquipment.fromRecord).toList();

  Future<TrainingEquipmentCatalog> loadCatalog() async =>
      TrainingEquipmentCatalog(await findAll());

  Future<CustomTrainingEquipment> create(
    String name,
    EquipmentCategory category,
  ) {
    final id = CustomTrainingExerciseIdGenerator().generate().replaceFirst(
      'custom-exercise:',
      'custom-equipment:',
    );
    return _write(id, name: name, category: category, creating: true);
  }

  Future<CustomTrainingEquipment> update(
    String id,
    String name,
    EquipmentCategory category,
  ) => _write(id, name: name, category: category);

  Future<CustomTrainingEquipment> setArchived(String id, bool archived) =>
      _write(id, archived: archived);

  Future<void> linkHistoricalOccurrence({
    required String historicalId,
    required String equipmentId,
  }) => database.runTransaction(
    storeNames: const [_store, IndexedDbStoreNames.activeTrainingDrafts],
    mode: IndexedDbTransactionMode.readWrite,
    action: (tx) async {
      if (historicalId == equipmentId) {
        throw const FormatException('Select an independent equipment master.');
      }
      final sourceRecord = await tx.findById(_store, historicalId);
      final targetRecord = await tx.findById(_store, equipmentId);
      if (sourceRecord == null || targetRecord == null) {
        throw StateError('Equipment changed. Reload the list.');
      }
      final source = CustomTrainingEquipment.fromRecord(sourceRecord);
      final target = CustomTrainingEquipment.fromRecord(targetRecord);
      if (source.category != null ||
          source.historicalOccurrences.length != 1 ||
          target.category == null ||
          target.archived) {
        throw const FormatException(
          'Select an unresolved snapshot and an active master.',
        );
      }
      for (final raw in await tx.findAll(
        IndexedDbStoreNames.activeTrainingDrafts,
      )) {
        if (_hasEquipment(
          ActiveTrainingDraft.fromRecord(raw).entryState,
          source.id,
        )) {
          throw StateError(
            'Snapshot identity is referenced by an active draft or plan.',
          );
        }
      }
      final occurrence = source.historicalOccurrences.single;
      final existing = (await tx.findAll(
        _store,
      )).map(CustomTrainingEquipment.fromRecord);
      if (existing.any(
        (item) =>
            item.id != source.id &&
            item.historicalOccurrences.contains(occurrence),
      )) {
        throw StateError(
          'This historical snapshot already has an association.',
        );
      }
      final linked = CustomTrainingEquipment(
        id: target.id,
        name: target.name,
        category: target.category,
        historicalOccurrences: [...target.historicalOccurrences, occurrence],
      );
      await tx.put(_store, linked.toRecord());
      await tx.deleteById(_store, source.id);
    },
  );

  Future<void> deleteUnused(String id) => database.runTransaction(
    storeNames: const [
      _store,
      IndexedDbStoreNames.trainingRecords,
      IndexedDbStoreNames.activeTrainingDrafts,
    ],
    mode: IndexedDbTransactionMode.readWrite,
    action: (tx) async {
      final raw = await tx.findById(_store, id);
      if (raw == null) return;
      final item = CustomTrainingEquipment.fromRecord(raw);
      for (final raw in await tx.findAll(
        IndexedDbStoreNames.activeTrainingDrafts,
      )) {
        final draft = ActiveTrainingDraft.fromRecord(raw);
        if (_hasEquipment(draft.entryState, id)) {
          throw StateError(
            'Equipment is referenced by an active draft or plan.',
          );
        }
      }
      if (item.historicalOccurrences.isNotEmpty ||
          (await tx.findAll(
            IndexedDbStoreNames.trainingRecords,
          )).any((record) => _hasEquipment(record['data'], id))) {
        throw StateError('Equipment has recorded usage. Archive it instead.');
      }
      await tx.deleteById(_store, id);
    },
  );

  static bool _hasEquipment(Object? node, String id) {
    if (node is List) return node.any((value) => _hasEquipment(value, id));
    if (node is! Map) return false;
    return node['catalogId'] == id ||
        node['equipmentId'] == id ||
        node.values.any((value) => _hasEquipment(value, id));
  }

  Future<CustomTrainingEquipment> _write(
    String id, {
    String? name,
    EquipmentCategory? category,
    bool? archived,
    bool creating = false,
  }) => database.runTransaction(
    storeNames: const [_store],
    mode: IndexedDbTransactionMode.readWrite,
    action: (tx) async {
      final previous = await tx.findById(_store, id);
      if (creating != (previous == null)) {
        throw StateError('Custom equipment identity changed.');
      }
      final current = previous == null
          ? null
          : CustomTrainingEquipment.fromRecord(previous);
      final requested = name?.trim() ?? current!.name;
      if (requested.isEmpty) {
        throw const FormatException('Equipment name is required.');
      }
      final normalized = requested.toLowerCase();
      if (name != null &&
          (canonicalEquipmentId(name: requested) != null ||
              (await tx.findAll(_store))
                  .map(CustomTrainingEquipment.fromRecord)
                  .any(
                    (other) =>
                        other.id != id &&
                        other.name.toLowerCase() == normalized,
                  ))) {
        throw const FormatException(
          'Equipment name conflicts with an existing entry.',
        );
      }
      final result = CustomTrainingEquipment.fromRecord(
        CustomTrainingEquipment(
          id: id,
          name: requested,
          category: category ?? current?.category,
          archived: archived ?? current?.archived ?? false,
          historicalOccurrences: current?.historicalOccurrences ?? const [],
        ).toRecord(),
      );
      await tx.put(_store, result.toRecord());
      return result;
    },
  );

  /// Retain unresolved snapshots as separate candidates. Identical spelling
  /// alone is insufficient evidence that two records used the same equipment.
  Future<void> registerHistoricalOccurrences() => database.runTransaction(
    storeNames: const [_store, IndexedDbStoreNames.trainingRecords],
    mode: IndexedDbTransactionMode.readWrite,
    action: (tx) async {
      final existing = (await tx.findAll(
        _store,
      )).map(CustomTrainingEquipment.fromRecord).toList();
      final claimed = existing
          .expand((value) => value.historicalOccurrences)
          .toSet();
      final usedIds = existing.map((value) => value.id).toSet();
      final records = await tx.findAll(IndexedDbStoreNames.trainingRecords);
      for (final raw in records) {
        final record = PersistedTrainingRecord.fromRecord(raw);
        if (record.recordVersion !=
            PersistedTrainingRecord.version2RecordVersion) {
          continue;
        }
        final session = record.dataV2;
        final occurrences = [
          for (final (index, exercise) in session.exercises.indexed)
            (slot: 'exercise:$index', snapshot: exercise.equipment),
          for (final (index, cardio) in session.cardioEntries.indexed)
            (slot: 'cardio:$index', snapshot: cardio.equipment),
        ];
        for (final entry in occurrences) {
          final snapshot = entry.snapshot;
          if (snapshot == null ||
              canonicalEquipmentId(
                    catalogId: snapshot.catalogId,
                    name: snapshot.name,
                  ) !=
                  null) {
            continue;
          }
          final occurrence = legacyTrainingEquipmentOccurrence(
            record.id,
            entry.slot,
            snapshot,
          );
          if (!claimed.add(occurrence)) continue;
          final id = 'custom-equipment:$occurrence';
          if (!usedIds.add(id)) {
            throw StateError('Historical equipment identity collision.');
          }
          final equipment = CustomTrainingEquipment(
            id: id,
            name: snapshot.name,
            category: null,
            historicalOccurrences: [occurrence],
          );
          await tx.put(_store, equipment.toRecord());
        }
      }
    },
  );
}
