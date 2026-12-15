import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../core/models/meal_data.dart';
import '../../core/repositories/food_repository.dart';
import '../food/services/food_submit_service.dart';
import '../operation_date/services/operation_date_service.dart';
import 'coffee_model.dart';
import 'coffee_platform.dart';
import 'coffee_repository.dart';

class CoffeeController extends ChangeNotifier with WidgetsBindingObserver {
  CoffeeController(
    this.repository, {
    DateTime Function()? clock,
    CoffeePlatform? platform,
  }) : _clock = clock ?? DateTime.now,
       _platform = platform ?? CoffeePlatform() {
    WidgetsBinding.instance.addObserver(this);
    _visible =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }
  final CoffeeRepository repository;
  final DateTime Function() _clock;
  final CoffeePlatform _platform;
  final _monotonic = Stopwatch()..start();
  CoffeeJson? data;
  CoffeeSession? session;
  String? error;
  bool soundUnavailable = false;
  bool busy = false;
  bool _visible = true, _disposed = false;
  bool _available = true, _skipNext = false;
  bool _wakeRequested = false;
  int _highestElapsed = 0;
  int _wall = 0, _mono = 0;
  Timer? _timer;
  Future<void>? _initializing;
  final tick = ValueNotifier<int>(0);
  final timerRoute = ValueNotifier<bool>(false);

  void setTimerRoute(bool visible) {
    if (!_disposed) timerRoute.value = visible;
  }

  int get now => _clock().millisecondsSinceEpoch;
  int get elapsed => session?.phase == CoffeePhase.running
      ? max(_highestElapsed, session!.elapsed(now))
      : session?.elapsed(now) ?? 0;
  bool get available => _available;

  void setAvailable(bool enabled) {
    _available = enabled;
    if (enabled) {
      _initializing = null;
      unawaited(load());
    } else {
      _platform.stop();
      _schedule();
    }
  }

  bool get active => session != null && session!.phase != CoffeePhase.stopped;
  CoffeeJson get settings => coffeeMap(data?['settings'] ?? {});
  List<CoffeeJson> get beans => coffeeRows(data?['beans'] ?? []);
  List<CoffeeJson> get logs => coffeeRows(data?['logs'] ?? [])
    ..sort(
      (a, b) => (coffeeMap(b['session'])['started'] as int).compareTo(
        coffeeMap(a['session'])['started'] as int,
      ),
    );

  List<CoffeeRecipe> recipes(bool ice) {
    final values = coffeeRows(
      data?['recipes'] ?? [],
    ).map(CoffeeRecipe.read).where((r) => r.ice == ice).toList();
    final example = CoffeeRecipe.example(ice);
    if (!values.any((recipe) => recipe.id == example.id)) {
      values.insert(0, example);
    }
    return values;
  }

  CoffeeJson? get selected => beans
      .where((b) => b['id'] == data?['selected'] && b['archived'] != true)
      .firstOrNull;

  Future<void> load() => _initializing ??= _load();
  Future<void> _load() async {
    try {
      _apply(await repository.load());
      await _updateAlarms(skip: true);
    } catch (e) {
      error = e.toString();
    }
    _schedule();
    _signal();
  }

  void _signal() {
    if (!_disposed) notifyListeners();
  }

  void _apply(CoffeeJson state) {
    final previous = session?.id;
    data = state;
    session = state['session'] == null
        ? null
        : CoffeeSession.read(coffeeMap(state['session']));
    if (session?.id != previous || session?.phase != CoffeePhase.running) {
      _highestElapsed = 0;
    }
    if (!_disposed) tick.value = elapsed;
  }

  Future<bool> _perform(Future<void> Function() work) async {
    if (busy || _disposed || !_available) return false;
    busy = true;
    error = null;
    _signal();
    try {
      await load();
      if (data == null) throw StateError('Coffee storage is unavailable.');
      await work();
      return true;
    } catch (e) {
      error = e.toString();
      return false;
    } finally {
      busy = false;
      _schedule();
      _signal();
    }
  }

  Future<void> _write(void Function(CoffeeJson) update) async {
    _apply(await repository.change(update));
  }

  Future<bool> change(void Function(CoffeeJson) update) =>
      _perform(() => _write(update));

  Future<bool> _replace(CoffeeSession current, CoffeeSession? next) async {
    var written = false;
    await _write((state) {
      final raw = state['session'];
      if (raw == null) return;
      final stored = CoffeeSession.read(coffeeMap(raw));
      if (stored.id != current.id ||
          stored.phase != current.phase ||
          stored.boundary != current.boundary ||
          stored.checked != current.checked ||
          stored.events.length != current.events.length) {
        return;
      }
      state['session'] = next?.json;
      written = true;
    });
    return written;
  }

  Future<void> testSound() async {
    if (settings['alarm'] == false) return;
    final unlocked = await _platform.unlock();
    soundUnavailable =
        !unlocked ||
        !_platform.play(const [
          120,
        ], coffeeNumber(settings['gain'] ?? .7, max: 1));
    _signal();
  }

  Future<bool> start(CoffeeBrew brew) async {
    final sound = settings['alarm'] != false
        ? _platform.unlock()
        : Future.value(false);
    return _perform(() async {
      final snapshot = CoffeeBrew.read(brew.json);
      final time = now;
      _wall = 0;
      final next = CoffeeSession(
        coffeeId(),
        snapshot,
        CoffeePhase.running,
        time,
        0,
        null,
        time,
        {'start'},
      );
      await _write((state) {
        if (state['session'] != null) {
          throw StateError('Finish or discard the current brew first.');
        }
        state['session'] = next.json;
      });
      if (settings['alarm'] != false) {
        soundUnavailable =
            !await sound ||
            !_visible ||
            !_platform.play(const [
              120,
            ], coffeeNumber(settings['gain'] ?? .7, max: 1));
      }
    });
  }

  Future<bool> pause() => _perform(() async {
    final current = session;
    if (current == null || current.phase != CoffeePhase.running) return;
    final time = current.phase == CoffeePhase.running
        ? current.started + current.pauses + elapsed
        : max(now, current.checked);
    await _replace(
      current,
      current.change(phase: CoffeePhase.paused, boundary: time, checked: time),
    );
    _platform.stop();
  });

  Future<bool> resume() {
    final sound = settings['alarm'] != false
        ? _platform.unlock()
        : Future.value(false);
    return _perform(() async {
      final current = session;
      if (current == null || current.phase != CoffeePhase.paused) return;
      final time = max(now, current.boundary!);
      await _replace(
        current,
        current.change(
          phase: CoffeePhase.running,
          pauses: current.pauses + time - current.boundary!,
          checked: time,
          warning: current.clockWarning || now < current.boundary!,
        ),
      );
      _wall = 0;
      if (settings['alarm'] != false) soundUnavailable = !await sound;
    });
  }

  Future<bool> stop() => _perform(() async {
    final current = session;
    if (current == null || current.phase == CoffeePhase.stopped) return;
    final time = current.phase == CoffeePhase.running
        ? current.started + current.pauses + elapsed
        : max(now, current.checked);
    final date = (await const OperationDateService().current()).value;
    await _replace(
      current,
      current.change(
        phase: CoffeePhase.stopped,
        pauses:
            current.pauses +
            (current.phase == CoffeePhase.paused
                ? time - current.boundary!
                : 0),
        boundary: time,
        checked: time,
        operationDate: date,
      ),
    );
    _platform.stop();
  });

  Future<bool> discard() => _perform(() async {
    if (session case final current?) await _replace(current, null);
    _platform.stop();
  });

  Future<bool> save(CoffeeJson review) => _perform(() async {
    if (session case final stopped?) {
      CoffeeRepository.validateReview(review);
      await _write(
        (state) => CoffeeRepository.saveBrew(state, stopped, review),
      );
    }
  });

  Future<bool> logWater(String id, int amount) => _perform(() async {
    coffeeInt(amount, 1, 1000000);
    final found = logs.firstWhere((record) => record['id'] == id);
    if (found['waterLogged'] != null) {
      throw StateError('Consumed volume has already been logged.');
    }
    final recordId = 'coffee-water-$id';
    final existing = (await FoodRepository.getAll())
        .where((record) => record.id == recordId)
        .firstOrNull;
    final date =
        existing?.date ?? (await const OperationDateService().current()).value;
    if (existing == null) {
      await FoodSubmitService.save(
        MealData(
          id: recordId,
          date: date,
          mealType: 'Water',
          items: const [],
          memo: 'Consumed black coffee',
          waterMl: amount.toDouble(),
        ),
        operationLocalDate: date,
      );
    }
    final readback = (await FoodRepository.getAll())
        .where((record) => record.id == recordId)
        .toList();
    if (readback.length != 1 || readback.single.waterMl != amount) {
      throw StateError('WATER readback does not match the entered volume.');
    }
    await _write((state) {
      final records = coffeeRows(state['logs']);
      records.firstWhere((record) => record['id'] == id)['waterLogged'] = {
        'date': date,
        'ml': amount,
      };
      state['logs'] = records;
    });
  });

  static List<({String id, int at, int priority, List<int> pattern})>
  alarmEvents(CoffeeBrew brew, int warning) {
    final r = brew.recipe;
    final events = <({String id, int at, int priority, List<int> pattern})>[];
    void add(String id, int second, List<int> pattern) {
      events.add((id: id, at: second * 1000, priority: 1, pattern: pattern));
      if (warning > 0 && second > warning) {
        events.add((
          id: 'warning-$id',
          at: (second - warning) * 1000,
          priority: 0,
          pattern: const [120],
        ));
      }
    }

    for (var i = 1; i < r.stages.length; i++) {
      if (r.stages[i].alarm) {
        add('stage-$i', r.stages[i].start, const [120, 120, -150, 120, 120]);
      }
    }
    if (r.drawAlarm) add('draw', r.draw, const [500]);
    if (r.finishAlarm) {
      add('finish', r.finish, const [120, 120, 120, -150, 120, 120, 120]);
    }
    return events..sort(
      (a, b) => a.at != b.at
          ? b.at.compareTo(a.at)
          : b.priority.compareTo(a.priority),
    );
  }

  Future<void> _updateAlarms({required bool skip}) async {
    final current = session;
    if (current == null || current.phase != CoffeePhase.running) return;
    final time = now;
    final mono = _monotonic.elapsedMilliseconds;
    final invalid =
        time < current.checked ||
        (!skip && _wall != 0 && ((time - _wall) - (mono - _mono)).abs() > 2500);
    _wall = time;
    _mono = mono;
    final elapsed = this.elapsed;
    final due = alarmEvents(current.brew, (settings['warning'] ?? 5) as int)
        .where(
          (event) => event.at <= elapsed && !current.events.contains(event.id),
        )
        .toList();
    if (due.isEmpty && (!invalid || current.clockWarning) && !skip) return;
    final next = current.change(
      checked: max(time, current.started + current.pauses + elapsed),
      events: {...current.events, ...due.map((e) => e.id)},
      warning: invalid || current.clockWarning,
    );
    final applied = await _replace(current, next);
    if (invalid || skip) _signal();
    if (applied &&
        !skip &&
        !invalid &&
        _visible &&
        due.isNotEmpty &&
        elapsed - due.first.at < 1200 &&
        settings['alarm'] != false) {
      soundUnavailable = !_platform.play(
        due.first.pattern,
        coffeeNumber(settings['gain'] ?? .7, max: 1),
      );
      _signal();
    }
  }

  void _schedule() {
    if (_disposed) return;
    _timer?.cancel();
    final wake = _available && _visible && active && settings['wake'] != false;
    if (wake != _wakeRequested) {
      _wakeRequested = wake;
      unawaited(_platform.keepAwake(wake));
    }
    if (!_available || !_visible || session?.phase != CoffeePhase.running) {
      return;
    }
    _timer = Timer(const Duration(milliseconds: 200), () async {
      if (_disposed) return;
      _highestElapsed = elapsed;
      tick.value = elapsed;
      if (!busy) {
        busy = true;
        try {
          final skip = _skipNext;
          _skipNext = false;
          await _updateAlarms(skip: skip);
        } catch (e) {
          error = e.toString();
          _signal();
        } finally {
          busy = false;
        }
      }
      _schedule();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _visible) return;
    _visible = visible;
    if (!visible) {
      _platform.stop();
      _schedule();
    } else {
      _skipNext = true;
      if (!_disposed) tick.value = elapsed;
      _schedule();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _platform.dispose();
    tick.dispose();
    timerRoute.dispose();
    super.dispose();
  }
}
