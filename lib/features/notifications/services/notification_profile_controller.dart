import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/device_settings_controller.dart';
import '../../../core/services/system_diagnostics.dart';
import '../../../core/state/app_initialization_state.dart';
import '../../reminders/models/reminder_occurrence.dart';
import '../../reminders/services/reminder_occurrence_service.dart';
import '../../repositories/app_repository_container.dart';
import '../../schedule/services/schedule_recurrence_service.dart';
import '../models/notification_time_zone.dart';
import 'notification_projection.dart';
import 'google_calendar_rules.dart';
import 'ios_reminder_link.dart';
import 'push_bridge.dart';

enum NotificationReconciliationState {
  idle,
  pending,
  syncing,
  synchronized,
  failed,
}

@immutable
class NotificationRuntimeStatus {
  const NotificationRuntimeStatus({
    this.permission = 'unknown',
    this.subscription = 'unknown',
    this.profile = 'missing',
    this.reconciliation = NotificationReconciliationState.idle,
    this.pendingSync = false,
    this.nextTrigger,
    this.pendingProjections = 0,
    this.lastPushResult,
    this.failedSubscriptions = 0,
    this.quotaState = 'unknown',
    this.error,
  });

  final String permission;
  final String subscription;
  final String profile;
  final NotificationReconciliationState reconciliation;
  final bool pendingSync;
  final DateTime? nextTrigger;
  final int pendingProjections;
  final String? lastPushResult;
  final int failedSubscriptions;
  final String quotaState;
  final String? error;

  NotificationRuntimeStatus copyWith({
    String? permission,
    String? subscription,
    String? profile,
    NotificationReconciliationState? reconciliation,
    bool? pendingSync,
    DateTime? nextTrigger,
    bool clearNextTrigger = false,
    int? pendingProjections,
    String? lastPushResult,
    int? failedSubscriptions,
    String? quotaState,
    String? error,
    bool clearError = false,
  }) => NotificationRuntimeStatus(
    permission: permission ?? this.permission,
    subscription: subscription ?? this.subscription,
    profile: profile ?? this.profile,
    reconciliation: reconciliation ?? this.reconciliation,
    pendingSync: pendingSync ?? this.pendingSync,
    nextTrigger: clearNextTrigger ? null : (nextTrigger ?? this.nextTrigger),
    pendingProjections: pendingProjections ?? this.pendingProjections,
    lastPushResult: lastPushResult ?? this.lastPushResult,
    failedSubscriptions: failedSubscriptions ?? this.failedSubscriptions,
    quotaState: quotaState ?? this.quotaState,
    error: clearError ? null : (error ?? this.error),
  );
}

class NotificationProfileController
    extends ValueNotifier<NotificationRuntimeStatus> {
  NotificationProfileController({
    PushBridge? bridge,
    Future<SharedPreferences> Function()? preferencesLoader,
    String? apiBase,
  }) : _bridge = bridge ?? const PushBridge(),
       _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
       _apiBase = apiBase ?? NotificationProfileController.apiBase,
       super(const NotificationRuntimeStatus());

  static const apiBase = String.fromEnvironment('OR_APP_NOTIFICATION_API');
  static const _profileIdKey = 'or_app_notification_profile_id_v1';
  static const _profileSecretKey = 'or_app_notification_profile_secret_v1';
  static const _installationIdKey = 'or_app_notification_installation_id_v1';
  static const _outboxKey = 'or_app_notification_outbox_v1';
  static final instance = NotificationProfileController();

  late final IosReminderLink reminderLink = IosReminderLink(
    _preferencesLoader,
    _bridge.randomToken,
  );

  Future<void> handoffNativeReminder(
    String occurrenceId,
    String dueAt,
    bool suppress,
  ) async {
    await initialize();
    if (!configured || _apiBase.isEmpty || _installationId == null) {
      throw StateError('Web Push handoff unavailable.');
    }
    await _bridge.request(
      '$_apiBase/v1/profiles/$_profileId/installations/$_installationId/native-reminder',
      'PUT',
      token: _profileSecret,
      body: jsonEncode({
        'occurrenceId': occurrenceId,
        'dueAt': dueAt,
        'suppress': suppress,
      }),
    );
  }

  final googleCalendar = ValueNotifier<Map<String, dynamic>>(const {});

  Future<Map<String, dynamic>> googleRequest(
    String action,
    String method, {
    Map<String, Object>? body,
  }) async {
    await initialize();
    if (!configured || _apiBase.isEmpty) {
      throw StateError('notification_profile_required');
    }
    final profile = _profileId;
    final raw = await _bridge.request(
      '$_apiBase/v1/profiles/$profile/google/$action',
      method,
      token: _profileSecret,
      body: body == null ? null : jsonEncode(body),
    );
    if (profile != _profileId || _disposed) {
      throw StateError('notification_profile_changed');
    }
    final result = jsonDecode(raw) as Map<String, dynamic>;
    if (result.containsKey('mode')) googleCalendar.value = result;
    return result;
  }

  final PushBridge _bridge;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final String _apiBase;
  String? _profileId;
  String? _profileSecret;
  String? _installationId;
  bool _initialized = false;
  bool _syncRequested = false;
  Future<void>? _syncLoop;
  bool _reconcileRequested = false;
  Future<void>? _reconcileLoop;
  StreamSubscription<void>? _onlineSubscription;
  AppInitializationController? _repositoryInitializationController;
  VoidCallback? _repositoryReadyListener;
  bool _disposed = false;

  String? get profileId => _profileId;

  /// Schedules and reminders are explicitly pinned to Japan civil time.
  /// Browser locale is intentionally not a persistence input.
  String get timeZone => notificationTimeZoneAsiaTokyo;
  bool get configured => _profileId != null && _profileSecret != null;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final preferences = await _preferencesLoader();
      _profileId = preferences.getString(_profileIdKey);
      _profileSecret = preferences.getString(_profileSecretKey);
      _installationId = preferences.getString(_installationIdKey);
      _installationId ??= _bridge.randomToken();
      await preferences.setString(_installationIdKey, _installationId!);
      _initialized = true;
      value = value.copyWith(
        permission: _bridge.permission(),
        profile: configured ? 'configured' : 'missing',
        pendingSync: preferences.containsKey(_outboxKey),
        clearError: true,
      );
      if (configured && preferences.containsKey(_outboxKey)) {
        unawaited(syncPending());
      }
      _listenForNetworkRecovery();
    } catch (error) {
      // Notification profile storage is optional at boot.  Keep the UI and
      // existing application data available, and allow a later retry.
      _initialized = false;
      value = value.copyWith(
        permission: _bridge.permission(),
        profile: 'unavailable',
        error: 'Notification profile storage is unavailable.',
      );
      rethrow;
    }
  }

  Future<String> createProfile() async {
    _requireApi();
    await initialize();
    final profileId = _bridge.randomToken(24);
    final profileSecret = _bridge.randomToken(32);
    final recoverySecret = _bridge.randomToken(32);
    await _bridge.request(
      '$_apiBase/v1/profiles/$profileId',
      'POST',
      body: jsonEncode({
        'profileId': profileId,
        'profileSecret': profileSecret,
        'recoverySecret': recoverySecret,
      }),
    );
    await _storeProfile(profileId, profileSecret);
    return recoverySecret;
  }

  Future<void> recoverProfile(String profileId, String recoverySecret) async {
    _requireApi();
    final raw = await _bridge.request(
      '$_apiBase/v1/profiles/$profileId/recover',
      'POST',
      body: jsonEncode({'recoverySecret': recoverySecret.trim()}),
    );
    final result = jsonDecode(raw) as Map<String, dynamic>;
    await _storeProfile(profileId, result['profileSecret'] as String);
  }

  Future<String> createPairingPayload() async {
    await initialize();
    if (!configured) {
      throw StateError('Notification Profile is not configured.');
    }
    final code = _bridge.randomToken(32);
    await _bridge.request(
      '$_apiBase/v1/profiles/$_profileId/pairing',
      'POST',
      token: _profileSecret,
      body: jsonEncode({'code': code}),
    );
    return jsonEncode({'v': 1, 'profileId': _profileId, 'code': code});
  }

  Future<void> consumePairingPayload(String payload) async {
    _requireApi();
    await initialize();
    final parsed = jsonDecode(payload) as Map<String, dynamic>;
    final profileId = parsed['profileId'] as String;
    final raw = await _bridge.request(
      '$_apiBase/v1/profiles/$profileId/pairing/consume',
      'POST',
      body: jsonEncode({
        'code': parsed['code'],
        'installationId': _installationId,
      }),
    );
    final result = jsonDecode(raw) as Map<String, dynamic>;
    await _storeProfile(profileId, result['profileSecret'] as String);
  }

  Future<void> enablePush() async {
    _requireApi();
    await initialize();
    if (!configured) {
      throw StateError('Notification Profile is not configured.');
    }
    final keyRaw = await _bridge.request(
      '$_apiBase/v1/vapid-public-key',
      'GET',
    );
    final key =
        (jsonDecode(keyRaw) as Map<String, dynamic>)['publicKey'] as String;
    final subscription = jsonDecode(await _bridge.subscribe(key));
    await _bridge.request(
      '$_apiBase/v1/profiles/$_profileId/installations/$_installationId/subscription',
      'PUT',
      token: _profileSecret,
      body: jsonEncode(subscription),
    );
    value = value.copyWith(
      permission: _bridge.permission(),
      subscription: 'active',
      clearError: true,
    );
    await reconcileFromRepositories();
  }

  String get _diagnosticsUrl =>
      '$_apiBase/v1/profiles/$_profileId/installations/$_installationId/diagnostics';

  Future<void> sendDiagnostic(String variant, {required bool delayed}) async {
    _requireApi();
    await initialize();
    if (!configured || _bridge.permission() != 'granted') {
      throw StateError('Enable notifications on this installation first.');
    }
    if (!await _bridge.prepareDiagnostics()) {
      throw StateError('The active push worker does not support diagnostics.');
    }
    await _bridge.request(
      _diagnosticsUrl,
      'POST',
      token: _profileSecret,
      body: jsonEncode({'variant': variant, 'delaySeconds': delayed ? 60 : 0}),
    );
  }

  Future<List<Map<String, dynamic>>> readDiagnostics() async {
    _requireApi();
    await initialize();
    if (!configured) return [];
    final raw = await _bridge.request(
      _diagnosticsUrl,
      'GET',
      token: _profileSecret,
    );
    final response = jsonDecode(raw) as Map<String, dynamic>;
    final tests = (response['tests'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    for (final test in tests) {
      try {
        final receipt =
            jsonDecode(
                  await _bridge.diagnosticReceipt(test['variant'] as String),
                )
                as Map<String, dynamic>;
        if (receipt['id'] == test['id']) test['receipt'] = receipt;
      } catch (_) {
        // The server record is still useful if local storage is unavailable.
      }
    }
    return tests;
  }

  /// Starts a safe recovery once the authoritative repository container is
  /// ready. This is deliberately non-blocking for Flutter's first frame.
  Future<void> startBackgroundRecovery() async {
    await initialize();
    if (!configured || _disposed) return;
    _listenForNetworkRecovery();
    _requestRepositoryRecovery();
    await syncPending();
  }

  /// Runs on foreground and browser online recovery. The queue is single
  /// flight, while repository reconciliation is coalesced and drained again
  /// when a change arrives during an in-flight pass.
  Future<void> recoverOnForeground() async {
    await initialize();
    if (!configured || _disposed) return;
    _requestRepositoryRecovery();
    final authorization = googleCalendar.value['authorization'];
    if (authorization is Map &&
        const {
          'prepared',
          'authorizing',
          'exchanging',
          'authorized',
        }.contains(authorization['phase'])) {
      await refreshStatus();
    }
    await syncPending();
  }

  Future<void> reconcileFromRepositories() {
    _reconcileRequested = true;
    return _ensureReconcileLoop();
  }

  Future<void> _ensureReconcileLoop() {
    final active = _reconcileLoop;
    if (active != null) return active;
    final future = _drainRepositoryReconciliations();
    _reconcileLoop = future;
    return future.whenComplete(() {
      if (!identical(_reconcileLoop, future)) return;
      _reconcileLoop = null;
      if (_reconcileRequested &&
          !_disposed &&
          AppRepositoryRegistry.hasContainer) {
        unawaited(_ensureReconcileLoop());
      }
    });
  }

  Future<void> _drainRepositoryReconciliations() async {
    await initialize();
    if (!configured || !AppRepositoryRegistry.hasContainer || _disposed) {
      // A direct reconciliation request can arrive before notification setup
      // or repository readiness (Calendar does this after its first load).
      // Leaving the request set makes whenComplete immediately start another
      // drain, creating an unbounded microtask loop. Repository readiness and
      // profile setup have their own listeners which request a fresh pass.
      _reconcileRequested = false;
      return;
    }
    while (_reconcileRequested && !_disposed) {
      _reconcileRequested = false;
      try {
        await _reconcileFromRepositoriesOnce();
      } catch (error) {
        // IndexedDB transaction failures surface as DOM Event objects on web.
        // Repository reconciliation is a recoverable background operation, so
        // keep its retry request durable in controller state instead of
        // allowing the Event to escape an unawaited startup Future and become
        // a window.onerror. Foreground/online recovery requests another pass.
        value = value.copyWith(
          reconciliation: NotificationReconciliationState.failed,
          pendingSync: true,
          error: 'Notification schedule recovery is pending.',
        );
        SystemDiagnostics.instance.record(
          'NOTIFICATION',
          'NOTIFICATION_REPOSITORY_RECOVERY_FAILED',
          fields: <String, Object?>{
            'errorType': error.runtimeType.toString(),
            'retryPending': true,
          },
        );
        return;
      }
    }
  }

  Future<void> _reconcileFromRepositoriesOnce() async {
    if (googleCalendar.value.isEmpty) await refreshStatus();
    final now = DateTime.now().toUtc();
    final start = DateTime.now();
    final end = start.add(const Duration(days: 120));
    final container = AppRepositoryRegistry.container;
    final schedules = await ScheduleRecurrenceService(
      container.schedules,
    ).inRange(DateTimeRange(start: start, end: end));
    final reminders = await ReminderOccurrenceService(
      container.reminders,
    ).inRange(DateTimeRange(start: start, end: end));
    final privacy =
        DeviceSettingsController.instance.value.notificationPrivacyMode;
    final googleSelected = googleCalendar.value['mode'] == 'google';
    final rules = googleSelected
        ? googleCalendarRules(
            schedules: await container.schedules.findAll(),
            reminders: await container.reminders.findDefinitions(),
            states: await container.reminders.findStates(),
            through: end,
            privacy: privacy,
          )
        : null;
    final occurrences = <NotificationSourceOccurrence>[
      for (final schedule in schedules)
        if (!schedule.occurrenceExcluded &&
            !schedule.completed &&
            schedule.notificationOffsetsMinutes.isNotEmpty)
          NotificationSourceOccurrence(
            entityType: 'schedule',
            entityId: schedule.id,
            localDate: schedule.localDate,
            allDay: schedule.allDay,
            startTime: schedule.startTime,
            endTime: schedule.endTime,
            endDate: schedule.endDate,
            timeZone: schedule.notificationTimeZone,
            offsetsMinutes: schedule.notificationOffsetsMinutes,
            title: schedule.title,
          ),
      for (final reminder in reminders)
        if (reminder.status == ReminderOccurrenceStatus.pending &&
            reminder.definition.notificationOffsetsMinutes.isNotEmpty)
          NotificationSourceOccurrence(
            entityType: 'reminder',
            entityId: reminder.id,
            localDate: reminder.localDate,
            allDay: reminder.definition.allDay,
            startTime: reminder.definition.time,
            endTime: reminder.definition.endTime,
            timeZone: reminder.definition.notificationTimeZone,
            offsetsMinutes: reminder.definition.notificationOffsetsMinutes,
            title: reminder.definition.title,
          ),
    ];
    final projections = NotificationProjectionPlanner(
      _bridge.wallTimeToEpoch,
    ).project(occurrences, privacyMode: privacy, now: now);
    await reminderLink.initialize();
    await reminderLink.project(projections);
    final body = jsonEncode({
      'generation': '${now.microsecondsSinceEpoch}',
      'googleRules': ?rules,
      'projections': projections.map((value) => value.toJson()).toList(),
    });
    final preferences = await _preferencesLoader();
    await preferences.setString(_outboxKey, body);
    value = value.copyWith(
      reconciliation: NotificationReconciliationState.pending,
      pendingSync: true,
      pendingProjections: projections.length,
      nextTrigger: projections.isEmpty ? null : projections.first.triggerAt,
      clearNextTrigger: projections.isEmpty,
    );
    await syncPending();
  }

  Future<void> syncPending() {
    _syncRequested = true;
    return _ensureSyncLoop();
  }

  Future<void> _ensureSyncLoop() {
    final active = _syncLoop;
    if (active != null) return active;
    final future = _drainPendingSync();
    _syncLoop = future;
    return future.whenComplete(() {
      if (!identical(_syncLoop, future)) return;
      _syncLoop = null;
      // A caller can arrive after the final loop condition but before the
      // completion callback. Start another drain instead of dropping wakeup.
      if (_syncRequested && !_disposed) unawaited(_ensureSyncLoop());
    });
  }

  Future<void> _drainPendingSync() async {
    await initialize();
    if (!configured || _apiBase.isEmpty || _disposed) return;
    final preferences = await _preferencesLoader();
    while (_syncRequested && !_disposed) {
      _syncRequested = false;
      final body = preferences.getString(_outboxKey);
      if (body == null) continue;
      final profileId = _profileId;
      final profileSecret = _profileSecret;
      if (profileId == null || profileSecret == null) return;
      value = value.copyWith(
        reconciliation: NotificationReconciliationState.syncing,
        pendingSync: true,
      );
      try {
        await _bridge.request(
          '$_apiBase/v1/profiles/$profileId/projections/reconcile',
          'PUT',
          token: profileSecret,
          body: body,
        );
        final current = preferences.getString(_outboxKey);
        final sameProfile =
            profileId == _profileId && profileSecret == _profileSecret;
        if (sameProfile && current == body) {
          await preferences.remove(_outboxKey);
        } else {
          // A later generation or replacement profile won the race. Keep it
          // durable and drain it before this single-flight loop exits.
          _syncRequested = true;
        }
        value = value.copyWith(
          reconciliation: NotificationReconciliationState.synchronized,
          pendingSync: preferences.containsKey(_outboxKey),
          clearError: true,
        );
        await refreshStatus();
      } catch (error) {
        if (error.toString().contains('google_rules_required') &&
            googleCalendar.value['mode'] != 'google') {
          await refreshStatus();
        }
        // The persisted body remains untouched. A future foreground/online
        // recovery, or a caller writing a newer generation, resumes it.
        value = value.copyWith(
          reconciliation: NotificationReconciliationState.failed,
          pendingSync: true,
          error: error.toString(),
        );
        return;
      }
    }
  }

  Future<void> refreshStatus() async {
    await initialize();
    final serviceWorker = await _bridge.serviceWorkerState();
    value = value.copyWith(
      permission: _bridge.permission(),
      subscription: serviceWorker,
      profile: configured ? 'configured' : 'missing',
    );
    if (!configured || _apiBase.isEmpty) return;
    final profile = _profileId;
    try {
      final raw = await _bridge.request(
        '$_apiBase/v1/profiles/$profile/status',
        'GET',
        token: _profileSecret,
      );
      if (_disposed || _profileId != profile) return;
      final status = jsonDecode(raw) as Map<String, dynamic>;
      final google = status['google'];
      if (google is Map<String, dynamic> && !_disposed) {
        final needsRules =
            google['mode'] == 'google' &&
            (googleCalendar.value['mode'] != 'google' ||
                (google['projectionVersion'] == 1 &&
                    googleCalendar.value['projectionVersion'] != 1));
        googleCalendar.value = google;
        if (needsRules) unawaited(reconcileFromRepositories());
      }
      value = value.copyWith(
        pendingProjections: status['pendingProjections'] as int? ?? 0,
        nextTrigger: DateTime.tryParse(
          status['nextTriggerAt'] as String? ?? '',
        ),
        clearNextTrigger: status['nextTriggerAt'] == null,
        lastPushResult: status['lastPushResult'] as String?,
        failedSubscriptions: status['failedSubscriptions'] as int? ?? 0,
        quotaState: status['quotaState'] as String? ?? 'unknown',
        clearError: true,
      );
    } catch (error) {
      if (!_disposed && _profileId == profile) {
        value = value.copyWith(error: error.toString());
      }
    }
  }

  Future<void> _storeProfile(String profileId, String profileSecret) async {
    final preferences = await _preferencesLoader();
    await preferences.setString(_profileIdKey, profileId);
    await preferences.setString(_profileSecretKey, profileSecret);
    if (_profileId != profileId) googleCalendar.value = const {};
    _profileId = profileId;
    _profileSecret = profileSecret;
    value = value.copyWith(profile: 'configured', clearError: true);
    _listenForNetworkRecovery();
    _requestRepositoryRecovery();
    unawaited(syncPending());
  }

  void _listenForNetworkRecovery() {
    if (_onlineSubscription != null || _disposed) return;
    _onlineSubscription = _bridge.onlineEvents.listen((_) {
      unawaited(recoverOnForeground());
    });
  }

  void _requestRepositoryRecovery() {
    if (_disposed || !configured) return;
    final controller = AppRepositoryRegistry.controller;
    if (!identical(_repositoryInitializationController, controller)) {
      final previousController = _repositoryInitializationController;
      final previousListener = _repositoryReadyListener;
      if (previousController != null && previousListener != null) {
        previousController.removeListener(previousListener);
      }
      _repositoryInitializationController = controller;
      _repositoryReadyListener = () {
        final current = _repositoryInitializationController;
        if (current == null ||
            !current.value.canWrite ||
            !AppRepositoryRegistry.hasContainer ||
            _disposed) {
          return;
        }
        current.removeListener(_repositoryReadyListener!);
        _repositoryReadyListener = null;
        unawaited(reconcileFromRepositories());
      };
      controller.addListener(_repositoryReadyListener!);
    }
    _repositoryReadyListener?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    reminderLink.dispose();
    googleCalendar.dispose();
    _onlineSubscription?.cancel();
    final controller = _repositoryInitializationController;
    final listener = _repositoryReadyListener;
    if (controller != null && listener != null) {
      controller.removeListener(listener);
    }
    _repositoryReadyListener = null;
    _repositoryInitializationController = null;
    super.dispose();
  }

  void _requireApi() {
    if (_apiBase.isEmpty) {
      throw StateError('Notification API is not configured.');
    }
  }

  @visibleForTesting
  void resetForTesting() {
    _profileId = null;
    _profileSecret = null;
    _installationId = null;
    _initialized = false;
    _syncRequested = false;
    _reconcileRequested = false;
    value = const NotificationRuntimeStatus();
  }
}
