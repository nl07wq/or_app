import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/operation_button.dart';
import '../services/ios_reminder_link_platform.dart';
import '../services/notification_profile_controller.dart';

class GoogleCalendarLinkSettings extends StatefulWidget {
  const GoogleCalendarLinkSettings({super.key, required this.profile});
  final NotificationProfileController profile;

  @override
  State<GoogleCalendarLinkSettings> createState() =>
      _GoogleCalendarLinkSettingsState();
}

class _GoogleCalendarLinkSettingsState
    extends State<GoogleCalendarLinkSettings> {
  bool _busy = false;
  String? _message;
  DateTime? _testDue;
  Timer? _refresh;
  bool _visible = false;

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  void _poll() {
    _refresh?.cancel();
    final data = widget.profile.googleCalendar.value;
    if (!_visible || !widget.profile.configured || data['configured'] != true) {
      return;
    }
    final pending = data['pending'] as int? ?? 0;
    final waiting =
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
                else if (!configured)
                  'Google OAuth の初期設定待ち',
                'GOOGLE ACCOUNT  ${connected ? 'CONNECTED' : 'DISCONNECTED'}',
                'O.R.L.O.  ${calendarReady ? 'READY' : 'PENDING'}',
                'SYNC  $state · ${status['pending'] ?? 0} PENDING · ${status['failed'] ?? 0} FAILED',
                if (mode == 'draining') 'Google 側の通知を削除中です。',
                if (last != null)
                  '最終同期 ${formatTokyo(DateTime.fromMillisecondsSinceEpoch(last, isUtc: true))}',
                if (error != null) _guidance(error),
                if (status['conflictRisk'] == true)
                  '時刻が近いため、Google と WEB PUSH の両方で通知される可能性があります。',
              ].join('\n'),
            ),
          ),
          if (!connected || state == 'AUTH_REQUIRED')
            OperationButton(
              text: 'CONNECT GOOGLE ACCOUNT',
              icon: Icons.link,
              onPressed: available
                  ? () => _run(() async {
                      final data = await profile.googleRequest(
                        'connect',
                        'POST',
                      );
                      final uri = Uri.parse(data['url'] as String);
                      if (uri.scheme != 'https' ||
                          uri.host !=
                              'or-app-notifications.or-app-notifications.workers.dev' ||
                          !uri.path.startsWith('/v1/google/authorize/')) {
                        throw const FormatException();
                      }
                      openReminderShortcut(uri);
                    })
                  : null,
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
