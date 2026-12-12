import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/services/system_diagnostics.dart';
import '../../../core/widgets/operation_button.dart';
import '../services/google_oauth_launch.dart';
import '../services/notification_profile_controller.dart';

class GoogleCalendarLinkSettings extends StatefulWidget {
  const GoogleCalendarLinkSettings({super.key, required this.profile});
  final NotificationProfileController profile;

  @override
  State<GoogleCalendarLinkSettings> createState() =>
      _GoogleCalendarLinkSettingsState();
}

class _GoogleCalendarLinkSettingsState extends State<GoogleCalendarLinkSettings>
    with WidgetsBindingObserver {
  bool _busy = false;
  String? _message;
  DateTime? _testDue;
  Timer? _refresh;
  bool _visible = false;
  Uri? _authorizationUrl;
  String? _preparedAttempt;
  String? _documentAttempt;
  String? _statusSignature;

  void _record(String event, String id, [String? phase]) {
    SystemDiagnostics.instance.record(
      'GOOGLE_OAUTH',
      event,
      fields: {'attempt': id, 'phase': ?phase},
    );
  }

  Map<String, dynamic>? get _authorization =>
      widget.profile.googleCalendar.value['authorization']
          as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.profile.googleCalendar.addListener(_statusChanged);
  }

  void _statusChanged() {
    if (!_visible) return;
    final id = _authorization?['id'] as String?;
    final phase = _authorization?['phase'] as String?;
    final ready = widget.profile.googleCalendar.value['calendarReady'] == true;
    final signature = '$id:$phase:$ready';
    if (id != null && signature != _statusSignature) {
      _statusSignature = signature;
      _record('STATUS_REFRESHED', id, ready ? 'calendar_ready' : phase);
    }
    if (_preparedAttempt != id || phase != 'prepared') {
      _preparedAttempt = null;
      _authorizationUrl = null;
    }
    _poll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final id = _authorization?['id'] as String?;
    if (!_visible || id == null) return;
    if (state == AppLifecycleState.hidden) {
      _record('PWA_HIDDEN', id);
      _refresh?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      _record('PWA_RESUMED', id);
      unawaited(
        _run(() async {
          await widget.profile.googleRequest('status', 'GET');
        }),
      );
    }
  }

  Future<void> _prepareAuthorization() => _run(() async {
    final profile = widget.profile;
    final data = await profile.googleRequest('connect', 'POST');
    if (!mounted) return;
    final authorization = data['authorization'] as Map<String, dynamic>;
    final uri = Uri.parse(data['url'] as String);
    if (uri.scheme != 'https' ||
        uri.authority !=
            'or-app-notifications.or-app-notifications.workers.dev' ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 5 ||
        uri.pathSegments[0] != 'v1' ||
        uri.pathSegments[1] != 'google' ||
        uri.pathSegments[2] != 'authorize' ||
        uri.pathSegments[3] != profile.profileId ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(uri.pathSegments[4])) {
      throw const FormatException();
    }
    _preparedAttempt = authorization['id'] as String;
    _authorizationUrl = uri;
    _documentAttempt = _preparedAttempt;
    _record('REQUEST_PREPARED', _preparedAttempt!);
    await profile.googleRequest('status', 'GET');
  });

  void _launchAuthorization() {
    final uri = _authorizationUrl;
    final id = _preparedAttempt;
    if (uri == null || id == null || id != _authorization?['id']) return;
    final expires = _authorization?['expires'] as int?;
    if (expires == null || expires <= DateTime.now().millisecondsSinceEpoch) {
      unawaited(
        _run(() async {
          await widget.profile.googleRequest('status', 'GET');
        }),
      );
      return;
    }
    final outcome = launchGoogleAuthorization(uri);
    _record('EXTERNAL_LAUNCH', id, outcome);
    setState(() {
      _message = outcome == 'requested'
          ? 'Google の認証を終えたら、元の OR-APP に戻ってください。'
          : '認証画面を開けませんでした。ブラウザで許可し、もう一度お試しください。';
    });
    _poll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.profile.googleCalendar.removeListener(_statusChanged);
    _refresh?.cancel();
    super.dispose();
  }

  void _poll() {
    _refresh?.cancel();
    final data = widget.profile.googleCalendar.value;
    if (!_visible ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden ||
        !widget.profile.configured ||
        data['configured'] != true) {
      return;
    }
    final pending = data['pending'] as int? ?? 0;
    final waiting =
        _authorization?['phase'] == 'prepared' &&
            _documentAttempt == _authorization?['id'] ||
        _authorization?['phase'] == 'authorizing' ||
        _authorization?['phase'] == 'exchanging' ||
        pending > 0 ||
        data['mode'] == 'draining' && data['state'] == 'PENDING' ||
        data['connected'] == true &&
            data['calendarReady'] != true &&
            data['state'] == 'PENDING';
    if (!waiting) return;
    _refresh = Timer(const Duration(seconds: 5), () async {
      try {
        await widget.profile.googleRequest('status', 'GET');
      } catch (_) {
        if (mounted) setState(() => _message = '接続状況を取得できません。');
        return;
      }
      if (mounted) _poll();
    });
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) setState(() => _message = _guidance(error.toString()));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _poll();
      }
    }
  }

  String _guidance(String code) {
    const messages = {
      'native_cleanup_required':
          'iOS REMINDER LINK を WEB PUSH に戻し、登録済みの通知を削除してください。',
      'authorization_cancelled': 'Google の認証がキャンセルされました。',
      'google_request_construction_failed': 'Worker が Google リクエストを作成できませんでした。',
      'google_runtime_rejected': 'Worker が Google リクエストを送信前に拒否しました。',
      'google_timeout': 'Google の応答が制限時間内に届きませんでした。',
      'google_unexpected_redirect': 'Google から予期しない転送応答が返されました。',
      'oauth_invalid_grant': 'Google の認証コードが無効か期限切れです。接続をやり直してください。',
      'oauth_offline_access_missing': 'Google の応答にオフラインアクセス権限がありません。',
      'oauth_scope_mismatch': 'Google の応答に必要なカレンダー権限がありません。',
      'google_token_rejected': 'Google がトークン要求を拒否しました。',
      'token_temporarily_unavailable': 'Google のトークンサービスが一時的に利用できません。',
      'google_calendar_alarm_failed': '認証情報は保存済みです。カレンダーの初期化を再試行しています。',
      'google_credential_read_failed':
          'Worker が保存済みの認証情報を読み取れません。管理者に連絡してください。',
      'google_credential_encryption_failed': 'Worker が認証情報を安全に保存できませんでした。',
      'provider_rejected': 'Google Calendar API が要求を拒否しました。',
      'provider_retry': 'Google Calendar API の一時的なエラーです。',
      'google_token_response_invalid': 'Google のトークン応答を確認できません。',
      'oauth_configuration_changed':
          '認証中に Worker の OAuth 設定が変わりました。接続をやり直してください。',
      'oauth_redirect_uri_mismatch': 'Google が登録済みのリダイレクト URI と一致しないと報告しました。',
      'oauth_client_user_mismatch':
          'Personal モードのアプリを作成した Google アカウントで認証してください。',
      'oauth_unauthorized_client': 'Google がこの OAuth クライアントの認証フローを許可していません。',
      'oauth_invalid_scope': 'Google が要求された権限を拒否しました。',
      'oauth_invalid_client':
          'Google がクライアント認証を拒否しました（invalid_client）。同じ Web クライアントの有効な ID と Secret を確認してください。',
      'google_authorization_in_progress': 'ブラウザで進行中の Google 認証を完了してください。',
      'auth_required': '同じ Google アカウントで再接続してください。',
      'calendar_creation_uncertain':
          'カレンダー作成結果を確認できません。Google カレンダーを確認し、管理者へ連絡してください。',
      'calendar_missing': '専用カレンダーへのアクセスを確認してください。',
      'calendar_identity_conflict': '専用カレンダーへのアクセスを確認してください。',
      'deadline': 'Google 同期に間に合わない通知があります。WEB PUSH が使用される場合があります。',
      'awaiting_initial_sync': '既存の通知を準備中です。',
      'offline': '接続を確認してください。一時的なエラーは自動で再試行します。',
      'network': '接続を確認してください。一時的なエラーは自動で再試行します。',
      'google_test_already_pending': 'すでにテスト通知が予約されています。',
      'google_not_configured': '管理者による Google OAuth の初期設定が必要です。',
      'superseded_event_cleanup_pending': '以前の Google 通知を削除してから、新しい通知を登録します。',
    };
    for (final entry in messages.entries) {
      if (code.contains(entry.key)) return entry.value;
    }
    return 'Google Calendar LINK STATUS を確認してください。';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.profile.googleCalendar,
      widget.profile.reminderLink,
    ]),
    builder: (context, _) {
      final profile = widget.profile;
      final status = profile.googleCalendar.value;
      final configured = status['configured'] == true;
      final connected = status['connected'] == true;
      final calendarReady = status['calendarReady'] == true;
      final state = status['state'] as String? ?? 'PENDING';
      final mode = status['mode'] as String? ?? 'push';
      final available = profile.configured && configured && !_busy;
      final canEnable =
          available &&
          connected &&
          calendarReady &&
          mode != 'draining' &&
          state != 'AUTH_REQUIRED' &&
          !profile.reminderLink.enabled &&
          profile.reminderLink.flight == null;
      final last = status['lastSuccess'] as int?;
      final error = status['error'] as String?;
      final authorization = _authorization;
      final phase = authorization?['phase'] as String?;
      final inProgress = phase == 'authorizing' || phase == 'exchanging';
      final prepared = phase == 'prepared' && _authorizationUrl != null;
      final configuration = status['configuration'] as Map<String, dynamic>?;
      final configProblems = [
        for (final entry
            in configuration?.entries ?? const <MapEntry<String, dynamic>>[])
          if (entry.value is List && (entry.value as List).isNotEmpty)
            '${entry.key}  ${(entry.value as List).join(', ')}',
      ];
      final failure = status['failure'] as Map<String, dynamic>?;
      final test = status['test'];
      final confirmedTest = test is Map && test['verified'] == true
          ? DateTime.tryParse(test['dueAt'] as String? ?? '')
          : null;
      String formatTokyo(DateTime value) {
        final local = value.toUtc().add(const Duration(hours: 9));
        return '${local.toIso8601String().split('.').first.replaceFirst('T', ' ')} JST';
      }

      return ExpansionTile(
        title: const Text('GOOGLE CALENDAR LINK'),
        onExpansionChanged: (open) {
          _visible = open;
          if (!open) {
            _refresh?.cancel();
          } else if (profile.configured) {
            unawaited(
              _run(() async {
                await profile.googleRequest('status', 'GET');
              }),
            );
          }
        },
        children: [
          ListTile(
            title: const Text('LINK STATUS'),
            subtitle: Text(
              [
                if (!profile.configured)
                  '通知プロファイルを作成してください。'
                else if (configProblems.isNotEmpty) ...[
                  'CONFIGURATION INVALID',
                  ...configProblems,
                ] else if (!configured)
                  'Google OAuth の初期設定待ち',
                if (status['workerVersion'] != null &&
                    (!configured || failure != null))
                  'Worker ${status['workerVersion']}',
                'GOOGLE ACCOUNT  ${connected ? 'CONNECTED' : 'DISCONNECTED'}',
                'O.R.L.O.  ${calendarReady ? 'READY' : 'PENDING'}',
                'SYNC  $state · ${status['pending'] ?? 0} PENDING · ${status['failed'] ?? 0} FAILED',
                if (mode == 'draining') 'Google 側の通知を削除中です。',
                if (last != null)
                  '最終同期 ${formatTokyo(DateTime.fromMillisecondsSinceEpoch(last, isUtc: true))}',
                if (inProgress) 'ブラウザで Google 認証を完了し、元の OR-APP に戻ってください。',
                if (phase == 'expired') '認証の有効期限が切れました。接続をやり直してください。',
                if (phase == 'cancelled') 'Google の認証はキャンセルされました。',
                if (phase == 'failed' && authorization?['reason'] is String)
                  _guidance(authorization!['reason'] as String)
                else if (error != null)
                  _guidance(error),
                if (failure != null)
                  [
                    failure['operation'],
                    failure['category'],
                    if (failure['httpStatus'] != null)
                      'HTTP ${failure['httpStatus']}',
                    failure['providerCode'],
                    failure['retryable'] == true
                        ? 'RETRYABLE'
                        : 'NOT RETRYABLE',
                    if (failure['attemptId'] != null)
                      'ID ${failure['attemptId']}',
                  ].whereType<String>().join(' · '),
                if (status['conflictRisk'] == true)
                  '時刻が近いため、Google と WEB PUSH の両方で通知される可能性があります。',
              ].join('\n'),
            ),
          ),
          if ((!connected || state == 'AUTH_REQUIRED') && !inProgress)
            OperationButton(
              text: prepared
                  ? 'OPEN GOOGLE AUTHORIZATION'
                  : phase == 'prepared'
                  ? 'RESUME GOOGLE AUTHORIZATION'
                  : 'CONNECT GOOGLE ACCOUNT',
              icon: Icons.link,
              onPressed: !available
                  ? null
                  : prepared
                  ? _launchAuthorization
                  : _prepareAuthorization,
            ),
          if (phase == 'prepared' || phase == 'authorizing')
            TextButton(
              onPressed: available
                  ? () => _run(() async {
                      await profile.googleRequest(
                        'cancel',
                        'POST',
                        body: {'attemptId': authorization!['id'] as String},
                      );
                    })
                  : null,
              child: const Text('CANCEL AUTHORIZATION'),
            ),
          SwitchListTile(
            title: const Text('GOOGLE CALENDAR LINK'),
            value: mode == 'google',
            onChanged: mode == 'google' && available || canEnable
                ? (enabled) => _run(() async {
                    await profile.googleRequest(
                      'mode',
                      'PUT',
                      body: {'mode': enabled ? 'google' : 'push'},
                    );
                    await profile.reconcileFromRepositories();
                  })
                : null,
          ),
          if (profile.reminderLink.enabled)
            const Text('Google を有効にする前に iOS REMINDER LINK の削除を完了してください。'),
          OperationButton(
            text: 'TEST NOTIFICATION',
            icon: Icons.notifications_outlined,
            onPressed:
                available &&
                    calendarReady &&
                    mode != 'draining' &&
                    state != 'AUTH_REQUIRED'
                ? () => _run(() async {
                    final result = await profile.googleRequest('test', 'POST');
                    if (!mounted) return;
                    setState(() {
                      _testDue = DateTime.parse(result['dueAt'] as String);
                      _message = result['verified'] == true
                          ? 'Google イベントを確認しました。端末をロックして通知を確認してください。'
                          : 'Google イベントの確認待ちです。';
                    });
                    await profile.googleRequest('status', 'GET');
                  })
                : null,
          ),
          if (confirmedTest != null)
            Text('Google イベント確認済み  ${formatTokyo(confirmedTest)}')
          else if (_testDue != null)
            Text(formatTokyo(_testDue!)),
          if (connected)
            OperationButton(
              text: 'DISCONNECT GOOGLE ACCOUNT',
              icon: Icons.link_off,
              onPressed: available && mode != 'draining'
                  ? () => _run(() async {
                      await profile.googleRequest('disconnect', 'POST');
                    })
                  : null,
            ),
          if (state == 'FAILED')
            TextButton(
              onPressed: available
                  ? () => _run(() async {
                      await profile.googleRequest('retry', 'POST');
                      await profile.reconcileFromRepositories();
                    })
                  : null,
              child: const Text('RETRY'),
            ),
          if (_message != null) Text(_message!),
        ],
      );
    },
  );
}
