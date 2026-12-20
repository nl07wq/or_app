import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../core/models/meal_data.dart';
import '../../core/repositories/food_repository.dart';
import '../food/services/food_submit_service.dart';
import '../operation_date/services/operation_date_service.dart';
import 'coffee_model.dart';
import 'coffee_platform.dart';
import 'coffee_repository.dart';

typedef CoffeeAlarmEvent = ({
  String id,
  int at,
  int transition,
  int priority,
  List<int> pattern,
});

class CoffeeController extends ChangeNotifier with WidgetsBindingObserver {
  CoffeeController(
    this.repository, {
    DateTime Function()? clock,
    this.monotonicMilliseconds,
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
  final int Function()? monotonicMilliseconds;
  int get _monotonicNow =>
      monotonicMilliseconds?.call() ?? _monotonic.elapsedMilliseconds;
  CoffeeJson? data;
  CoffeeSession? session;
  String? error;
  CoffeeStockConflict? stockConflict;
  bool soundUnavailable = false;
  bool busy = false;
  bool _visible = true, _disposed = false;
  bool _available = true, _skipNext = false;
  bool _wakeRequested = false;
  int _highestElapsed = 0;
  int _wall = 0, _mono = 0;
  int _soundUntil = 0, _soundPriority = 0;
  (String, int)? _alarmScheduleKey;
  List<CoffeeAlarmEvent> _alarmSchedule = const [];
  Timer? _timer;
  Future<void>? _initializing;
  final tick = ValueNotifier<int>(0);
  final timerRoute = ValueNotifier<bool>(false);
  CoffeeJson? _reviewDraft;
  String? _reviewDraftId;
  Future<void> _draftWrites = Future.value();

  CoffeeJson reviewDraft(CoffeeSession session) {
    if (_reviewDraftId == session.id && _reviewDraft != null) {
      return _reviewDraft!;
    }
    final saved = data?['reviewDraft'];
    if (saved is Map && saved['sessionId'] == session.id) {
      _reviewDraft = coffeeMap(saved['review']);
    } else {
      final previous = data == null
          ? null
          : CoffeeRepository.previousTaste(data!, session.brew);
      final values = previous == null
          ? <String, Object?>{}
          : coffeeMap(previous['review']);
      final origins = <String, Object?>{};
      final draft = <String, Object?>{};
      for (final key in coffeeTaste) {
        draft[key] = values[key];
        if (values[key] != null) {
          origins[key] = {
            'type': 'previousRecord',
            'recordId': previous!['id'],
          };
        }
      }
      draft['tasteOrigins'] = origins;
      if (origins.isNotEmpty) draft['prefilledTaste'] = true;
      _reviewDraft = draft;
      updateReviewDraft(session, draft);
    }
    _reviewDraftId = session.id;
    return _reviewDraft!;
  }

  /// Snapshot each edit and serialize writes so older edits cannot win.
  void updateReviewDraft(CoffeeSession session, CoffeeJson draft) {
    _reviewDraftId = session.id;
    _reviewDraft = draft;
    final snapshot = coffeeMap(jsonDecode(jsonEncode(draft)));
    _draftWrites = _draftWrites
        .then((_) async {
          await repository.change((state) {
            final current = state['session'];
            if (current != null && coffeeMap(current)['id'] == session.id) {
              state['reviewDraft'] = {
                'sessionId': session.id,
                'review': snapshot,
              };
            }
          });
        })
        .catchError((Object e) {
          error = 'レビュー下書きを保存できませんでした: $e';
          _signal();
        });
  }

  void setTimerRoute(bool visible) {
    if (!_disposed) timerRoute.value = visible;
  }

  int get now => _clock().millisecondsSinceEpoch;
  int get elapsed => session?.phase == CoffeePhase.running
      ? min(
          session!.brew.recipe.finish * 1000,
          max(_highestElapsed, session!.elapsed(now)),
        )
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
    final index = values.indexWhere((recipe) => recipe.id == example.id);
    if (index == -1) {
      values.insert(0, example);
    } else if (jsonEncode(values[index].json) ==
        jsonEncode(CoffeeRecipe.example(ice, legacy: true).json)) {
      values[index] = example;
    } else if (jsonEncode(values[index].json) != jsonEncode(example.json) &&
        !values.any((recipe) => recipe.id == '${example.id}-v11')) {
      values.add(CoffeeRecipe.example(ice, alternate: true));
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
      if (active && _visible) await reactivateSound();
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
    final alarmWasEnabled = settings['alarm'] != false;
    data = state;
    if (alarmWasEnabled && settings['alarm'] == false) _cancelSound();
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
    stockConflict = null;
    _signal();
    try {
      await load();
      if (data == null) throw StateError('Coffee storage is unavailable.');
      await work();
      return true;
    } catch (e) {
      if (e is CoffeeStockConflict) stockConflict = e;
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
      if (next == null) state.remove('reviewDraft');
      written = true;
    });
    return written;
  }

  Future<void> reactivateSound({bool gesture = false}) async {
    if (settings['alarm'] == false) return;
    final unlocked = await (gesture
        ? _platform.unlock()
        : _platform.reactivate());
    if (_disposed || !_visible) return;
    soundUnavailable = !unlocked;
    _signal();
  }

  Future<void> testSound({bool countdown = false}) async {
    if (active || !_visible || settings['alarm'] == false) return;
    final unlocked = await _platform.unlock();
    if (_disposed || active || !_visible) return;
    soundUnavailable =
        !unlocked ||
        !_platform.play(
          countdown
              ? const [100, -900, 100, -900, 100, 100, 100, 100]
              : const [120],
          coffeeNumber(settings['gain'] ?? .7, max: 1),
          hz: countdown ? 1800 : 2000,
          gap: countdown ? 70 : 100,
          confirmationFrom: countdown ? 3 : null,
        );
    _signal();
  }

  void _cancelSound() {
    _platform.stop();
    _soundUntil = 0;
  }

  Future<bool> start(CoffeeBrew brew) async {
    final sound = settings['alarm'] != false
        ? _platform.unlock()
        : Future.value(false);
    return _perform(() async {
      _cancelSound();
      final snapshot = CoffeeBrew.read(brew.json);
      final time = now;
      final id = coffeeId();
      _wall = 0;
      final next = CoffeeSession(
        id,
        snapshot,
        CoffeePhase.running,
        time,
        0,
        null,
        time,
        {'$id/start'},
      );
      await _write((state) {
        if (state['session'] != null) {
          throw StateError('Finish or discard the current brew first.');
        }
        final bean = coffeeRows(
          state['beans'],
        ).where((b) => b['id'] == snapshot.bean['id']).firstOrNull;
        final stock = bean?['stock'] as num?;
        if (stock != null && stock < snapshot.grams) {
          throw CoffeeStockConflict(stock, snapshot.grams);
        }
        state['session'] = next.json;
      });
      if (settings['alarm'] != false) {
        soundUnavailable =
            !await sound ||
            !_visible ||
            _disposed ||
            !_platform.play(const [
              120,
            ], coffeeNumber(settings['gain'] ?? .7, max: 1));
      }
    });
  }

  Future<bool> pause() => _perform(() async {
    final current = session;
    if (current == null || current.phase != CoffeePhase.running) return;
    if (elapsed >= current.brew.recipe.finish * 1000) {
      await _updateAlarms(skip: !_visible);
      return;
    }
    _cancelSound();
    final time = current.phase == CoffeePhase.running
        ? current.started + current.pauses + elapsed
        : max(now, current.checked);
    await _replace(
      current,
      current.change(phase: CoffeePhase.paused, boundary: time, checked: time),
    );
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
    if (current.phase == CoffeePhase.running &&
        elapsed >= current.brew.recipe.finish * 1000) {
      await _updateAlarms(skip: !_visible);
      return;
    }
    _cancelSound();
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
  });

  Future<bool> discard() => _perform(() async {
    _cancelSound();
    await _draftWrites;
    if (session case final current?) await _replace(current, null);
    _reviewDraft = null;
    _reviewDraftId = null;
  });

  Future<bool> save(
    CoffeeJson review, {
    num? correctedStock,
    num? expectedStock,
    bool skipStock = false,
  }) => _perform(() async {
    await _draftWrites;
    if (session case final stopped?) {
      CoffeeRepository.validateReview(review);
      await _write(
        (state) => CoffeeRepository.saveBrew(
          state,
          stopped,
          review,
          correctedStock: correctedStock,
          expectedStock: expectedStock,
          skipStock: skipStock,
        ),
      );
      _reviewDraft = null;
      _reviewDraftId = null;
    }
  });

  Future<bool> correctStock(String id, int grams, {num? expectedStock}) =>
      _perform(
        () => _write((state) {
          coffeeInt(grams, 0, 1000000);
          final beans = coffeeRows(state['beans']);
          final bean = beans.where((b) => b['id'] == id).firstOrNull;
          if (bean == null ||
              bean['stock'] == null ||
              (expectedStock != null && bean['stock'] != expectedStock)) {
            throw StateError('対象の登録在庫が見つかりません。');
          }
          bean['stock'] = grams;
          state['beans'] = beans;
        }),
      );

  Future<bool> deleteBean(String id) =>
      _perform(() => _write((state) => CoffeeRepository.deleteBean(state, id)));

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

  static List<CoffeeAlarmEvent> alarmEvents(CoffeeBrew brew, int warning) {
    final r = brew.recipe;
    final events = <CoffeeAlarmEvent>[];
    void add(String id, int second, int earliest, {bool finish = false}) {
      final transition = second * 1000;
      events.add((
        id: id,
        at: transition,
        transition: transition,
        priority: finish ? 2 : 1,
        pattern: finish
            ? const [100, 100, 100, -180, 100, 100, 100]
            : const [100, 100, 100],
      ));
      for (var offset = min(warning, 3); offset > 0; offset--) {
        final at = second - offset;
        if (at < earliest || at <= 0) continue;
        events.add((
          id: '$id/countdown-$offset',
          at: at * 1000,
          transition: transition,
          priority: 0,
          pattern: const [100],
        ));
      }
    }

    for (var i = 1; i < r.stages.length; i++) {
      if (r.stages[i].alarm) {
        add('stage-$i', r.stages[i].start, r.stages[i - 1].start);
      }
    }
    if (r.drawAlarm) add('draw', r.draw, r.stages.last.start);
    if (r.finishAlarm) {
      add('finish', r.finish, r.draw, finish: true);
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
    final mono = _monotonicNow;
    final invalid =
        time < current.checked ||
        (!skip && _wall != 0 && ((time - _wall) - (mono - _mono)).abs() > 2500);
    _wall = time;
    _mono = mono;
    final elapsed = this.elapsed;
    String key(CoffeeAlarmEvent event) => '${current.id}/${event.id}';
    // V1.1 uses a short three-second advance warning by default.  Persisted
    // user choices (OFF/5/10) remain valid and are still respected.
    final warning = (settings['warning'] ?? 3) as int;
    final scheduleKey = (current.id, warning);
    if (scheduleKey != _alarmScheduleKey) {
      _alarmScheduleKey = scheduleKey;
      _alarmSchedule = alarmEvents(current.brew, warning);
    }
    final due = _alarmSchedule
        .where(
          (event) =>
              event.at <= elapsed &&
              !current.events.contains(key(event)) &&
              !current.events.contains(event.id),
        )
        .toList();
    final complete = elapsed >= current.brew.recipe.finish * 1000;
    if (!complete &&
        due.isEmpty &&
        (!invalid || current.clockWarning) &&
        !skip) {
      return;
    }
    final terminal =
        current.started + current.pauses + current.brew.recipe.finish * 1000;
    final date = complete
        ? (await const OperationDateService().current()).value
        : null;
    final next = current.change(
      phase: complete ? CoffeePhase.stopped : null,
      boundary: complete ? terminal : null,
      operationDate: date,
      checked: complete
          ? terminal
          : max(time, current.started + current.pauses + elapsed),
      events: {
        ...current.events,
        ...due.map(key),
        if (complete) '${current.id}/completed',
      },
      warning: invalid || current.clockWarning,
    );
    final applied = await _replace(current, next);
    if (invalid || skip || complete) _signal();
    if (applied && complete) _schedule();
    if (applied &&
        !skip &&
        !invalid &&
        _visible &&
        !_disposed &&
        settings['alarm'] != false) {
      final playbackElapsed = max(elapsed, current.elapsed(now));
      final eligible =
          due
              .where(
                (event) =>
                    playbackElapsed - event.at <= 500 &&
                    (event.priority != 0 || playbackElapsed < event.transition),
              )
              .toList()
            ..sort(
              (a, b) => b.priority != a.priority
                  ? b.priority.compareTo(a.priority)
                  : b.at.compareTo(a.at),
            );
      if (eligible.isEmpty) return;
      final event = eligible.first;
      final mono = _monotonicNow;
      if (mono < _soundUntil && event.priority <= _soundPriority) return;
      final gap = event.priority == 0 ? 0 : 70;
      soundUnavailable = !_platform.play(
        event.pattern,
        coffeeNumber(settings['gain'] ?? .7, max: 1),
        hz: event.priority == 0 ? 1800 : 2200,
        gap: gap,
      );
      _soundPriority = event.priority;
      _soundUntil =
          mono +
          event.pattern.fold<int>(
            10,
            (total, tone) => total + tone.abs() + (tone > 0 ? gap : 0),
          ) -
          gap;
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
      _cancelSound();
      _schedule();
    } else {
      _skipNext = true;
      if (!_disposed) tick.value = elapsed;
      if (active) unawaited(reactivateSound());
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
