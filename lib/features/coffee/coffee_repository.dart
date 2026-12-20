import 'dart:convert';

import '../../data/indexed_db/indexed_db_database_contract.dart';
import '../../data/indexed_db/indexed_db_store_names.dart';
import 'coffee_model.dart';

const _store = IndexedDbStoreNames.coffeeLab;
const _root = 'coffee-lab-v1';

class CoffeeStockConflict implements Exception {
  const CoffeeStockConflict(this.stock, this.usage);
  final num stock, usage;
  @override
  String toString() => '登録残量 ${stock}g / 使用量 ${usage}g';
}

class CoffeeRepository {
  const CoffeeRepository(this.database);
  final IndexedDbDatabase database;

  static CoffeeJson emptyRecord() => {
    'id': _root,
    'recordVersion': 1,
    'beans': <CoffeeJson>[],
    'recipes': <CoffeeJson>[],
    'logs': <CoffeeJson>[],
    'selected': null,
    'session': null,
    'settings': <String, Object?>{},
  };

  static CoffeeJson validate(CoffeeJson row) {
    if (row['id'] != _root || row['recordVersion'] != 1) {
      throw const FormatException('Unsupported Coffee Lab record.');
    }
    final beanIds = <String>{};
    for (final bean in coffeeRows(row['beans'])) {
      validateCoffeeBean(bean);
      if (!beanIds.add(bean['id'] as String)) {
        throw const FormatException('Duplicate bean.');
      }
    }
    final recipeIds = <String>{};
    for (final entry in coffeeRows(row['recipes'])) {
      final recipe = CoffeeRecipe.read(entry);
      if (!recipeIds.add(recipe.id)) {
        throw const FormatException('Duplicate recipe.');
      }
    }
    recipeIds.addAll([
      'example-hot',
      'example-ice',
      'example-hot-v11',
      'example-ice-v11',
    ]);
    if (row['selected'] != null && !beanIds.contains(row['selected'])) {
      throw const FormatException('Selected bean is missing.');
    }
    for (final bean in coffeeRows(row['beans'])) {
      for (final key in ['hotRecipe', 'iceRecipe']) {
        if (bean[key] != null && !recipeIds.contains(bean[key])) {
          throw const FormatException('Preferred recipe is missing.');
        }
      }
    }
    final logIds = <String>{};
    for (final log in coffeeRows(row['logs'])) {
      final session = CoffeeSession.read(coffeeMap(log['session']));
      if (session.phase != CoffeePhase.stopped ||
          session.id != log['id'] ||
          !logIds.add(session.id)) {
        throw const FormatException('Invalid brewing record identity.');
      }
      validateReview(coffeeMap(log['review']));
      if (log['waterLogged'] != null) {
        final water = coffeeMap(log['waterLogged']);
        coffeeInt(water['ml'], 1, 1000000);
        coffeeDate(water['date']);
      }
    }
    if (row['session'] != null) CoffeeSession.read(coffeeMap(row['session']));
    if (row['reviewDraft'] != null) {
      final draft = coffeeMap(row['reviewDraft']);
      if (row['session'] == null ||
          draft['sessionId'] != coffeeMap(row['session'])['id']) {
        throw const FormatException('Invalid Coffee review draft.');
      }
      validateReview(coffeeMap(draft['review']));
    }
    final settings = coffeeMap(row['settings']);
    for (final key in ['alarm', 'wake']) {
      if (settings[key] != null && settings[key] is! bool) {
        throw const FormatException('Invalid Coffee setting.');
      }
    }
    if (settings['gain'] != null) coffeeNumber(settings['gain'], max: 1);
    if (settings['warning'] != null &&
        ![0, 3, 5, 10].contains(settings['warning'])) {
      throw const FormatException('Invalid warning interval.');
    }
    for (final ice in [false, true]) {
      for (final strength in coffeeStrengths) {
        final value = settings['ratio-$ice-$strength'];
        if (value != null) coffeeNumber(value, min: .001);
      }
    }
    if (settings['iceFraction'] != null) {
      coffeeNumber(settings['iceFraction'], max: 1);
    }
    return row;
  }

  static void validateReview(CoffeeJson review) {
    for (final key in ['water', 'ice', 'yield', 'usage']) {
      if (review[key] != null) coffeeNumber(review[key]);
    }
    for (final label in coffeeTaste) {
      if (review[label] != null) coffeeInt(review[label], 1, 5);
    }
    for (final key in ['notes', 'taste', 'adjustment']) {
      if (review[key] != null && review[key] is! String) {
        throw const FormatException('Invalid notes.');
      }
    }
    if (review['tasteOrigins'] != null) {
      final origins = coffeeMap(review['tasteOrigins']);
      for (final entry in origins.entries) {
        if (!coffeeTaste.contains(entry.key)) {
          throw const FormatException('Invalid taste origin.');
        }
        final origin = coffeeMap(entry.value);
        if (origin['type'] != 'manual' &&
            !(origin['type'] == 'previousRecord' &&
                origin['recordId'] is String)) {
          throw const FormatException('Invalid taste origin.');
        }
      }
    }
    if (review['_raw'] != null) {
      final raw = coffeeMap(review['_raw']);
      for (final entry in raw.entries) {
        if (!const {'water', 'ice', 'yield', 'usage'}.contains(entry.key) ||
            entry.value is! String) {
          throw const FormatException('Invalid Coffee measurement draft.');
        }
      }
    }
  }

  static CoffeeJson? previousTaste(CoffeeJson state, CoffeeBrew brew) {
    final matches =
        coffeeRows(state['logs']).where((log) {
          final session = CoffeeSession.read(coffeeMap(log['session']));
          return brew.matchesTasteConditions(session.brew);
        }).toList()..sort((a, b) {
          final x = CoffeeSession.read(coffeeMap(a['session']));
          final y = CoffeeSession.read(coffeeMap(b['session']));
          return (y.boundary ?? y.started).compareTo(x.boundary ?? x.started);
        });
    return matches.firstOrNull;
  }

  Future<CoffeeJson> load() async =>
      validate(await database.findById(_store, _root) ?? emptyRecord());

  Future<CoffeeJson> change(void Function(CoffeeJson) update) =>
      database.runTransaction(
        storeNames: [_store],
        mode: IndexedDbTransactionMode.readWrite,
        action: (tx) async {
          final before = await tx.findById(_store, _root) ?? emptyRecord();
          final next = coffeeMap(jsonDecode(jsonEncode(before)));
          update(next);
          validate(next);
          await tx.put(_store, next);
          if (jsonEncode(await tx.findById(_store, _root)) !=
              jsonEncode(next)) {
            throw StateError('Coffee Lab readback failed.');
          }
          return next;
        },
      );

  static void saveBrew(
    CoffeeJson state,
    CoffeeSession session,
    CoffeeJson review, {
    num? correctedStock,
    num? expectedStock,
    bool skipStock = false,
  }) {
    final logs = coffeeRows(state['logs']);
    if (logs.any((record) => record['id'] == session.id)) return;
    final draft = state['session'];
    if (draft == null ||
        coffeeMap(draft)['id'] != session.id ||
        session.phase != CoffeePhase.stopped) {
      throw StateError('The stopped brew is no longer available.');
    }
    final beans = coffeeRows(state['beans']);
    final id = session.brew.bean['id'];
    final index = beans.indexWhere((bean) => bean['id'] == id);
    final bean = index < 0 ? {...session.brew.bean} : beans[index];
    if (correctedStock != null) {
      coffeeNumber(correctedStock);
      if (index < 0 ||
          bean['stock'] == null ||
          (expectedStock != null && bean['stock'] != expectedStock)) {
        throw StateError('登録残量が変更されています。レビューに戻ってください。');
      }
      bean['stock'] = correctedStock;
    }
    if (!skipStock && bean['stock'] != null && review['usage'] != null) {
      final stock = bean['stock'] as num;
      final usage = review['usage'] as num;
      final remaining = stock - usage;
      if (remaining < 0) {
        throw CoffeeStockConflict(stock, usage);
      }
      bean['stock'] = remaining;
    }
    bean['last'] = session.brew.conditions;
    if (index < 0) beans.add(bean);
    state['beans'] = beans;
    state['selected'] = id;
    state['logs'] = [
      ...logs,
      {
        'id': session.id,
        'session': session.json,
        'review': review,
        if (skipStock) 'stockUpdateSkipped': true,
        'waterLogged': null,
      },
    ];
    state['session'] = null;
    state.remove('reviewDraft');
  }

  /// Removes only the current Bean Shelf record. Historical brew logs retain
  /// their immutable bean snapshots and therefore remain readable.
  static void deleteBean(CoffeeJson state, String id) {
    final beans = coffeeRows(state['beans']);
    final index = beans.indexWhere((bean) => bean['id'] == id);
    if (index < 0) {
      throw StateError('対象の豆が見つかりません。');
    }
    final session = state['session'];
    if (session != null) {
      final current = CoffeeSession.read(coffeeMap(session));
      if (current.brew.bean['id'] == id) {
        throw StateError('この豆は抽出セッションで使用中のため削除できません。抽出を完了または破棄してください。');
      }
    }
    beans.removeAt(index);
    state['beans'] = beans;
    if (state['selected'] == id) state['selected'] = null;
  }
}
