import 'dart:math';

typedef CoffeeJson = Map<String, Object?>;
CoffeeJson coffeeMap(Object? value) => Map<String, Object?>.from(value as Map);
List<CoffeeJson> coffeeRows(Object? value) =>
    (value as List).map(coffeeMap).toList();

String coffeeName(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('A name is required.');
  }
  return value.trim();
}

double coffeeNumber(Object? value, {double min = 0, double max = 1000000}) {
  if (value is! num || !value.isFinite || value < min || value > max) {
    throw const FormatException('Numeric value is out of range.');
  }
  return value.toDouble();
}

int coffeeInt(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) {
    throw const FormatException('Integer value is out of range.');
  }
  return value;
}

String coffeeId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String coffeeTime(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

const coffeeStrengths = ['LIGHT', 'NORMAL', 'STRONG'];
const coffeeTaste = [
  'Acidity',
  'Bitterness',
  'Sweetness',
  'Body',
  'Aroma',
  'Aftertaste',
  '雑味 (higher = stronger off-flavor)',
  'Overall balance',
  'Overall satisfaction',
];
const coffeeBagColors = [0xff654233, 0xff84583c, 0xffa77c4f];

class CoffeeStage {
  const CoffeeStage(
    this.name,
    this.start,
    this.end,
    this.percent, {
    this.alarm = true,
  });
  final String name;
  final int start, end;
  final double percent;
  final bool alarm;

  factory CoffeeStage.read(CoffeeJson row) => CoffeeStage(
    coffeeName(row['name']),
    coffeeInt(row['start'], 0, 86399),
    coffeeInt(row['end'], 1, 86400),
    coffeeNumber(row['percent'], min: .001, max: 100),
    alarm: row['alarm'] as bool,
  );
  CoffeeJson get json => {
    'name': name,
    'start': start,
    'end': end,
    'percent': percent,
    'alarm': alarm,
  };
}

class CoffeeRecipe {
  CoffeeRecipe(
    this.id,
    this.name,
    this.ice,
    this.ratio,
    this.temperature,
    this.grind,
    this.fraction,
    List<CoffeeStage> stages,
    this.draw,
    this.finish, {
    this.drawAlarm = true,
    this.finishAlarm = true,
  }) : stages = List.unmodifiable(stages) {
    if (stages.isEmpty ||
        stages.first.start != 0 ||
        draw < stages.last.end ||
        finish < draw) {
      throw const FormatException(
        'Check first stage, draw-down and finish times.',
      );
    }
    var end = 0;
    var allocation = 0.0;
    for (final stage in stages) {
      if (stage.start < end || stage.end <= stage.start || stage.percent <= 0) {
        throw const FormatException(
          'Pouring stages must be ordered with positive times and allocations.',
        );
      }
      end = stage.end;
      allocation += stage.percent;
    }
    if ((allocation - 100).abs() > .000001) {
      throw const FormatException('Pouring allocations must total 100%.');
    }
  }
  final String id, name, grind;
  final bool ice, drawAlarm, finishAlarm;
  final double ratio, temperature, fraction;
  final List<CoffeeStage> stages;
  final int draw, finish;

  factory CoffeeRecipe.read(CoffeeJson row) => CoffeeRecipe(
    coffeeName(row['id']),
    coffeeName(row['name']),
    row['ice'] as bool,
    coffeeNumber(row['ratio'], min: .001),
    coffeeNumber(row['temperature'], min: 1, max: 100),
    row['grind'] as String,
    coffeeNumber(row['fraction'], max: 1),
    coffeeRows(row['stages']).map(CoffeeStage.read).toList(),
    coffeeInt(row['draw'], 0, 86400),
    coffeeInt(row['finish'], 1, 86400),
    drawAlarm: row['drawAlarm'] as bool,
    finishAlarm: row['finishAlarm'] as bool,
  );
  factory CoffeeRecipe.example(
    bool ice, {
    bool legacy = false,
    bool alternate = false,
  }) => CoffeeRecipe(
    '${ice ? 'example-ice' : 'example-hot'}${alternate ? '-v11' : ''}',
    '${ice ? 'ICE' : 'HOT'} / ILLUSTRATIVE${alternate ? ' 2:30' : ''}',
    ice,
    15,
    94,
    '',
    .4,
    [
      const CoffeeStage('BLOOM', 0, 30, 20),
      CoffeeStage('FIRST POUR', 30, legacy ? 75 : 60, 25),
      CoffeeStage('SECOND POUR', legacy ? 75 : 60, legacy ? 120 : 90, 25),
      CoffeeStage('FINAL POUR', legacy ? 120 : 90, legacy ? 165 : 120, 30),
    ],
    legacy ? 165 : 120,
    legacy ? 195 : 150,
  );
  CoffeeJson get json => {
    'id': id,
    'name': name,
    'ice': ice,
    'ratio': ratio,
    'temperature': temperature,
    'grind': grind,
    'fraction': fraction,
    'stages': stages.map((stage) => stage.json).toList(),
    'draw': draw,
    'finish': finish,
    'drawAlarm': drawAlarm,
    'finishAlarm': finishAlarm,
  };
}

class CoffeeBrew {
  CoffeeBrew({
    required CoffeeJson bean,
    required this.recipe,
    required this.strength,
    required this.grams,
    required this.ratio,
    required this.temperature,
    required this.grind,
    required this.fraction,
  }) : bean = Map.unmodifiable(bean) {
    if (!coffeeStrengths.contains(strength) || hot <= 0) {
      throw const FormatException(
        'Choose a strength and a positive usable hot-water amount.',
      );
    }
  }
  final CoffeeJson bean;
  final CoffeeRecipe recipe;
  final String strength, grind;
  final double grams, ratio, temperature, fraction;
  int get total => (grams * ratio).round();
  int get ice => recipe.ice ? (total * fraction).round() : 0;
  int get hot => total - ice;
  List<int> get targets {
    var allocation = 0.0;
    return [
      for (var i = 0; i < recipe.stages.length; i++)
        i == recipe.stages.length - 1
            ? hot
            : (hot * (allocation += recipe.stages[i].percent) / 100).round(),
    ];
  }

  factory CoffeeBrew.read(CoffeeJson row) => CoffeeBrew(
    bean: validateCoffeeBean(coffeeMap(row['bean'])),
    recipe: CoffeeRecipe.read(coffeeMap(row['recipe'])),
    strength: row['strength'] as String,
    grams: coffeeNumber(row['grams'], min: .001),
    ratio: coffeeNumber(row['ratio'], min: .001),
    temperature: coffeeNumber(row['temperature'], min: 1, max: 100),
    grind: row['grind'] as String,
    fraction: coffeeNumber(row['fraction'], max: 1),
  );
  CoffeeJson get json => {
    'bean': bean,
    'recipe': recipe.json,
    'strength': strength,
    'grams': grams,
    'ratio': ratio,
    'temperature': temperature,
    'grind': grind,
    'fraction': fraction,
  };
  CoffeeJson get conditions => {...json}..remove('bean');

  /// Match the actual brewing conditions, including the recipe snapshot.
  bool matchesTasteConditions(CoffeeBrew other) {
    final a = recipe, b = other.recipe;
    if (grind.isEmpty ||
        other.grind.isEmpty ||
        bean['id'] != other.bean['id'] ||
        a.ice != b.ice ||
        strength != other.strength ||
        grams != other.grams ||
        ratio != other.ratio ||
        grind != other.grind ||
        temperature != other.temperature ||
        (a.ice && fraction != other.fraction) ||
        a.id != b.id ||
        a.draw != b.draw ||
        a.finish != b.finish ||
        a.stages.length != b.stages.length) {
      return false;
    }
    for (var i = 0; i < a.stages.length; i++) {
      final x = a.stages[i], y = b.stages[i];
      if (x.name != y.name ||
          x.start != y.start ||
          x.end != y.end ||
          x.percent != y.percent) {
        return false;
      }
    }
    return true;
  }

  ({String name, int start, int end, int index, int add, int scale}) stage(
    int seconds,
  ) {
    final pours = recipe.stages;
    final cumulative = targets;
    for (var i = 0; i < pours.length; i++) {
      final stage = pours[i];
      if (seconds < stage.start) {
        return (
          name: 'WAIT · ${stage.name}',
          start: pours[i - 1].end,
          end: stage.start,
          index: i,
          add: 0,
          scale: cumulative[i - 1],
        );
      }
      if (seconds < stage.end) {
        return (
          name: stage.name,
          start: stage.start,
          end: stage.end,
          index: i + 1,
          add: cumulative[i] - (i == 0 ? 0 : cumulative[i - 1]),
          scale: cumulative[i],
        );
      }
    }
    if (seconds < recipe.draw) {
      return (
        name: 'WAIT · DRAW DOWN',
        start: pours.last.end,
        end: recipe.draw,
        index: pours.length,
        add: 0,
        scale: hot,
      );
    }
    return (
      name: seconds >= recipe.finish ? 'TARGET REACHED' : 'DRAW DOWN',
      start: recipe.draw,
      end: recipe.finish,
      index: pours.length + 1,
      add: 0,
      scale: hot,
    );
  }
}

CoffeeJson validateCoffeeBean(CoffeeJson bean) {
  coffeeName(bean['id']);
  coffeeName(bean['name']);
  for (final key in [
    'origin',
    'roast',
    'shop',
    'purchase',
    'roastDate',
    'opening',
    'grind',
  ]) {
    if (bean[key] != null && bean[key] is! String) {
      throw const FormatException('Invalid bean metadata.');
    }
  }
  for (final key in ['purchase', 'opening', 'roastDate']) {
    final value = bean[key] as String?;
    if (value == null || value.isEmpty) continue;
    coffeeDate(value);
  }
  coffeeInt(bean['bag'], 0, coffeeBagColors.length - 1);
  if (bean['archived'] is! bool) {
    throw const FormatException('Invalid archive state.');
  }
  if (bean['stock'] != null) coffeeNumber(bean['stock']);
  for (final key in ['last', 'favorite']) {
    if (bean[key] != null) {
      CoffeeBrew.read({
        ...coffeeMap(bean[key]),
        'bean': {
          'id': bean['id'],
          'name': bean['name'],
          'bag': bean['bag'],
          'archived': bean['archived'],
        },
      });
    }
  }
  for (final key in ['hotRecipe', 'iceRecipe']) {
    if (bean[key] != null) coffeeName(bean[key]);
  }
  return bean;
}

String coffeeDate(Object? value) {
  final text = coffeeName(value);
  final day = DateTime.tryParse(text);
  if (day == null || text != day.toIso8601String().substring(0, 10)) {
    throw const FormatException('Use a valid date in YYYY-MM-DD format.');
  }
  return text;
}

enum CoffeePhase { running, paused, stopped }

class CoffeeSession {
  CoffeeSession(
    this.id,
    this.brew,
    this.phase,
    this.started,
    this.pauses,
    this.boundary,
    this.checked,
    Set<String> events, {
    this.clockWarning = false,
    this.operationDate,
  }) : events = Set.unmodifiable(events);
  final String id;
  final CoffeeBrew brew;
  final CoffeePhase phase;
  final int started, pauses, checked;
  final int? boundary;
  final Set<String> events;
  final bool clockWarning;
  final String? operationDate;
  int elapsed(int now) =>
      max(0, (boundary ?? max(now, checked)) - started - pauses);

  CoffeeSession change({
    CoffeePhase? phase,
    int? pauses,
    int? boundary,
    int? checked,
    Set<String>? events,
    bool? warning,
    String? operationDate,
  }) => CoffeeSession(
    id,
    brew,
    phase ?? this.phase,
    started,
    pauses ?? this.pauses,
    (phase ?? this.phase) == CoffeePhase.running
        ? null
        : boundary ?? this.boundary,
    checked ?? this.checked,
    events ?? this.events,
    clockWarning: warning ?? clockWarning,
    operationDate: operationDate ?? this.operationDate,
  );

  factory CoffeeSession.read(CoffeeJson row) {
    final s = CoffeeSession(
      coffeeName(row['id']),
      CoffeeBrew.read(coffeeMap(row['brew'])),
      CoffeePhase.values.byName(row['phase'] as String),
      row['started'] as int,
      row['pauses'] as int,
      row['boundary'] as int?,
      row['checked'] as int,
      (row['events'] as List).cast<String>().toSet(),
      clockWarning: row['warning'] as bool,
      operationDate: row['operationDate'] as String?,
    );
    if (s.started <= 0 ||
        s.pauses < 0 ||
        s.checked < s.started ||
        (s.phase == CoffeePhase.running) != (s.boundary == null) ||
        (s.boundary ?? s.checked) < s.started + s.pauses ||
        (s.phase == CoffeePhase.stopped && s.operationDate == null)) {
      throw const FormatException('Invalid recovered brew timer.');
    }
    if (s.operationDate != null) coffeeDate(s.operationDate);
    return s;
  }
  CoffeeJson get json => {
    'id': id,
    'brew': brew.json,
    'phase': phase.name,
    'started': started,
    'pauses': pauses,
    'boundary': boundary,
    'checked': checked,
    'events': events.toList()..sort(),
    'warning': clockWarning,
    'operationDate': operationDate,
  };
}
