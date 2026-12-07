import '../../../core/models/training_equipment_snapshot.dart';
import 'equipment.dart';

class CustomTrainingEquipment {
  const CustomTrainingEquipment({
    required this.id,
    required this.name,
    required this.category,
    this.archived = false,
    this.historicalOccurrences = const [],
  });

  final String id;
  final String name;
  final EquipmentCategory? category;
  final bool archived;
  final List<String> historicalOccurrences;

  TrainingEquipmentSnapshot get snapshot =>
      TrainingEquipmentSnapshot(catalogId: id, name: name);

  Map<String, Object?> toRecord() => {
    'id': id,
    'recordVersion': 1,
    'name': name,
    'category': category?.name,
    'archived': archived,
    'historicalOccurrences': historicalOccurrences,
  };

  factory CustomTrainingEquipment.fromRecord(Map<String, Object?> record) {
    final id = record['id'];
    final name = record['name'];
    final category = record['category'];
    final archived = record['archived'];
    final occurrences = record['historicalOccurrences'];
    if (id is! String ||
        !RegExp(r'^custom-equipment:[0-9a-f-]+$').hasMatch(id) ||
        record['recordVersion'] != 1 ||
        name is! String ||
        name.trim().isEmpty ||
        (category != null && category is! String) ||
        archived is! bool ||
        occurrences is! List ||
        occurrences.any((value) => value is! String || value.isEmpty) ||
        occurrences.toSet().length != occurrences.length ||
        (category == null && occurrences.isEmpty)) {
      throw const FormatException('Invalid custom equipment master data.');
    }
    return CustomTrainingEquipment(
      id: id,
      name: name,
      category: category == null
          ? null
          : EquipmentCategory.values.byName(category as String),
      archived: archived,
      historicalOccurrences: List.unmodifiable(occurrences.cast<String>()),
    );
  }
}
