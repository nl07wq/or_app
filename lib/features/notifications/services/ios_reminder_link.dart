import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ios_reminder_link_contract.dart';
import 'notification_projection.dart';

typedef NativePushHandoff =
    Future<void> Function(String occurrenceId, String dueAt, bool suppress);

/// The device-local ledger is independent of Schedule/Reminder records.
/// Uncertain writes remain tracked so switching back can clean them up.
class IosReminderLink extends ChangeNotifier {
  IosReminderLink(this._load, this._token);

  final Future<SharedPreferences> Function() _load;
  final String Function() _token;
  Future<void>? _opening;
  late SharedPreferences _preferences;
  Map<String, dynamic> _state = {};
  List<Map<String, dynamic>> _desired = [];
  bool _hasSnapshot = false;
  bool _busy = false;
  Future<void>? _snapshotWrite;

  bool get enabled => _state['enabled'] == true;
  bool belongsTo(String? profileId) =>
      enabled && profileId != null && _state['profileId'] == profileId;
  bool get returningToPush => _state['returning'] == true;
  bool get setupVerified => _state['setupVerified'] == true;
  bool get hasTests =>
      _managed.values.any((item) => item['sourceType'] == 'diagnostic');
  bool get busy => _busy;
  String get status {
    final saved = (_state['status'] as String?) ?? 'WEB PUSH';
    if (enabled && flight == null && pending.isNotEmpty && saved == 'SYNCED') {
      return 'PENDING';
    }
    return saved;
  }

  Map<String, dynamic>? get flight =>
      (_state['flight'] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic> get _managed =>
      (_state['managed'] as Map?)?.cast<String, dynamic>() ?? {};

  Future<void> initialize() => _opening ??= _restore();

  Future<void> _restore() async {
    _preferences = await _load();
    final raw = _preferences.getString(reminderLinkStorageKey);
    if (raw != null) {
      _state = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final saved = _state['desired'];
      if (saved is List) _desired = saved.map(_occurrence).toList();
    }
    notifyListeners();
  }

  Future<void> _save(Map<String, dynamic> next) async {
    if (!await _preferences.setString(
      reminderLinkStorageKey,
      jsonEncode(next),
    )) {
      throw StateError('Reminder Link state could not be saved.');
    }
    _state = next;
    notifyListeners();
  }

  String _newId() => _token();

  Future<void> project(List<NotificationProjection> projections) async {
    _desired = projections.map(nativeOccurrence).toList(growable: false);
    _hasSnapshot = true;
    if (enabled &&
        !_busy &&
        jsonEncode(_state['desired']) != jsonEncode(_desired)) {
      final task = _save({..._state, 'desired': _desired});
      _snapshotWrite = task;
      try {
        await task;
      } finally {
        if (identical(_snapshotWrite, task)) _snapshotWrite = null;
      }
    } else {
      notifyListeners();
    }
  }

  Map<String, dynamic> _occurrence(dynamic value) =>
      (value as Map).cast<String, dynamic>();

  List<Map<String, dynamic>> get pending {
    final changes = <Map<String, dynamic>>[];
    final desired = {
      if (enabled && !returningToPush)
        for (final item in _desired) item['occurrenceId']: item,
    };
    for (final entry in _managed.entries) {
      final item = _occurrence(entry.value);
      if (item['sourceType'] == 'diagnostic') continue;
      if (!desired.containsKey(entry.key) &&
          (returningToPush || (enabled && _hasSnapshot))) {
        changes.add({...item, 'action': 'remove'});
      }
    }
    for (final entry in desired.entries) {
      final previous = _managed[entry.key];
      if (previous == null ||
          previous['outcome'] != 'synced' ||
          entry.value.entries.any((part) => previous[part.key] != part.value)) {
        changes.add({...entry.value, 'action': 'upsert'});
      }
    }
    return changes;
  }

  Future<void> enable(String profileId) async {
    await initialize();
    await _snapshotWrite;
    if (!setupVerified || flight != null || returningToPush || _busy) {
      throw StateError('Complete and confirm the native test reminder first.');
    }
    await _save({
      ..._state,
      'enabled': true,
      'profileId': profileId,
      'desired': _desired,
      'status': 'PENDING',
    });
  }

  Future<void> returnToPush() async {
    await initialize();
    await _snapshotWrite;
    if (flight != null || _busy) {
      throw StateError('Resolve the current handoff first.');
    }
    final needsCleanup = _managed.values.any(
      (item) => item['sourceType'] != 'diagnostic',
    );
    await _save({
      ..._state,
      'enabled': needsCleanup,
      'returning': needsCleanup,
      'status': needsCleanup ? 'PENDING · native cleanup required' : 'WEB PUSH',
    });
  }

  Future<Uri> prepare(
    Uri base, {
    bool test = false,
    bool cleanupTest = false,
  }) async {
    await initialize();
    await _snapshotWrite;
    if (flight != null || _busy) {
      throw StateError('Resolve the current handoff first.');
    }
    _busy = true;
    try {
      final id = _newId();
      final testDue = DateTime.now().toUtc().add(const Duration(minutes: 2));
      final candidates = test
          ? [
              {
                'sourceType': 'diagnostic',
                'sourceId': id,
                'occurrenceId': id,
                'title': 'OR-APP REMINDER LINK TEST',
                'body': 'OR-APP native reminder verification',
                'dueAt': testDue.toIso8601String(),
                'action': 'test',
              },
            ]
          : cleanupTest
          ? [
              for (final item in _managed.values)
                if (item['sourceType'] == 'diagnostic')
                  {..._occurrence(item), 'action': 'remove'},
            ]
          : pending;
      if (candidates.isEmpty) {
        throw StateError('No eligible pending reminders.');
      }
      final operations = <Map<String, dynamic>>[];
      Uri? url;
      for (final item in candidates.take(reminderLinkMaximumBatch)) {
        // Send only declared operation fields, never ledger metadata.
        final operation = {
          for (final key in [
            'action',
            'sourceType',
            'sourceId',
            'occurrenceId',
            'title',
            'body',
            'dueAt',
          ])
            key: item[key],
        };
        try {
          url = reminderLinkUrl(
            appBase: base,
            requestId: id,
            operations: [...operations, operation],
          );
          operations.add(operation);
        } on FormatException {
          if (operations.isEmpty) rethrow;
          break;
        }
      }
      final managed = {..._managed};
      for (final operation in operations) {
        final id = operation['occurrenceId'] as String;
        if (operation['action'] != 'remove') {
          managed[id] = {...operation, 'outcome': 'uncertain'};
        }
      }
      await _save({
        ..._state,
        'managed': managed,
        'flight': {
          'requestId': id,
          'operations': operations,
          'url': url.toString(),
        },
        'status': 'SYNCING · waiting for Shortcut result',
      });
      return url!;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> acknowledge(String receipt, NativePushHandoff handoff) async {
    await initialize();
    await _snapshotWrite;
    final active = flight;
    if (active == null || _busy) return false;
    _busy = true;
    try {
      final requestId = active['requestId'] as String;
      final operations = (active['operations'] as List)
          .map(_occurrence)
          .toList();
      final result = reminderLinkOutcomes(receipt, requestId, operations);
      if (result == null) return false;
      final managed = {..._managed};
      var verified = setupVerified;
      var failed = false;
      for (final operation in operations) {
        final id = operation['occurrenceId'] as String;
        final isDiagnostic = operation['sourceType'] == 'diagnostic';
        final outcome = result[id];
        final removed = outcome == 'removed' || outcome == 'missing';
        final written = outcome == 'created' || outcome == 'updated';
        if (!removed && !written) {
          failed = true;
          continue;
        }
        if (isDiagnostic && written) verified = true;
        if (!isDiagnostic &&
            written &&
            !_desired.any(
              (current) =>
                  current['occurrenceId'] == id &&
                  current.entries.every(
                    (part) => operation[part.key] == part.value,
                  ),
            )) {
          managed[id] = {...operation, 'outcome': 'stale'};
          failed = true;
          continue;
        }
        if (!isDiagnostic) {
          try {
            await handoff(id, operation['dueAt'] as String, written);
          } catch (_) {
            managed[id] = {...operation, 'outcome': 'handoff_failed'};
            failed = true;
            continue;
          }
        }
        if (removed) {
          managed.remove(id);
        } else {
          managed[id] = {...operation, 'outcome': 'synced'};
        }
      }
      final finishedReturning =
          returningToPush &&
          managed.values.every((item) => item['sourceType'] == 'diagnostic');
      await _save({
        ..._state,
        'managed': managed,
        'setupVerified': verified,
        'desired': _desired,
        'flight': null,
        if (finishedReturning) ...{'enabled': false, 'returning': false},
        'status': failed
            ? 'FAILED · native or Web Push handoff incomplete'
            : finishedReturning
            ? 'WEB PUSH'
            : 'SYNCED',
      });
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> acknowledgeFailure(String requestId, String status) async {
    await initialize();
    await _snapshotWrite;
    if (flight?['requestId'] != requestId ||
        _busy ||
        !['error', 'cancel'].contains(status)) {
      return false;
    }
    _busy = true;
    try {
      await _save({
        ..._state,
        'flight': null,
        'desired': _desired,
        'status': status == 'cancel' ? 'CANCELLED' : 'FAILED · Shortcut error',
      });
    } finally {
      _busy = false;
      notifyListeners();
    }
    return true;
  }
}
