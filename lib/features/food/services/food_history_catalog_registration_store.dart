import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum FoodHistoryReflectionChoice {
  thumbnailOnly,
  recordUpdated,
  databaseOnly;

  static FoodHistoryReflectionChoice? tryParse(String? value) {
    for (final choice in values) {
      if (choice.name == value) return choice;
    }
    return null;
  }
}

/// Durable links created by the HISTORY-only "ADD TO FOOD DATABASE" action.
///
/// Historical nutrition snapshots deliberately remain immutable.  The link is
/// therefore stored separately, keyed by the owning record and its stable item
/// identity, rather than attempting to infer registration from a food name.
class FoodHistoryCatalogRegistrationStore {
  FoodHistoryCatalogRegistrationStore._();

  static const _key = 'food_history_catalog_registrations_v1';
  static const _reflectionKey = 'food_history_catalog_reflections_v1';

  static String legacyItemKey(String mealId, int itemIndex) =>
      'legacy:$mealId:item:$itemIndex';

  static String v2ItemKey(String mealId, String mealItemId) =>
      'v2:$mealId:item:$mealItemId';

  static Future<Map<String, String>> readAll() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return const {};
    try {
      final decoded = Map<String, Object?>.from(jsonDecode(raw) as Map);
      return Map.unmodifiable({
        for (final entry in decoded.entries)
          if (entry.value is String) entry.key: entry.value as String,
      });
    } on Object {
      return const {};
    }
  }

  /// Explicit post-registration choices are stored separately so legacy
  /// registration links remain readable and keep their original meaning.
  static Future<Map<String, FoodHistoryReflectionChoice>>
  readReflections() async {
    final raw = (await SharedPreferences.getInstance()).getString(
      _reflectionKey,
    );
    if (raw == null) return const {};
    try {
      final decoded = Map<String, Object?>.from(jsonDecode(raw) as Map);
      final result = <String, FoodHistoryReflectionChoice>{};
      for (final entry in decoded.entries) {
        if (entry.value is! String) continue;
        final choice = FoodHistoryReflectionChoice.tryParse(
          entry.value as String,
        );
        if (choice != null) result[entry.key] = choice;
      }
      return Map.unmodifiable(result);
    } on Object {
      return const {};
    }
  }

  static Future<void> link({
    required String recordItemKey,
    required String catalogId,
  }) async {
    final current = Map<String, String>.from(await readAll())
      ..[recordItemKey] = catalogId;
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode(current),
    );
  }

  static Future<void> setReflection({
    required String recordItemKey,
    required FoodHistoryReflectionChoice choice,
  }) async {
    final current = Map<String, FoodHistoryReflectionChoice>.from(
      await readReflections(),
    )..[recordItemKey] = choice;
    await (await SharedPreferences.getInstance()).setString(
      _reflectionKey,
      jsonEncode({
        for (final entry in current.entries) entry.key: entry.value.name,
      }),
    );
  }

  static Future<void> clearReflection({required String recordItemKey}) async {
    final current = Map<String, FoodHistoryReflectionChoice>.from(
      await readReflections(),
    )..remove(recordItemKey);
    final preferences = await SharedPreferences.getInstance();
    if (current.isEmpty) {
      await preferences.remove(_reflectionKey);
      return;
    }
    await preferences.setString(
      _reflectionKey,
      jsonEncode({
        for (final entry in current.entries) entry.key: entry.value.name,
      }),
    );
  }
}
