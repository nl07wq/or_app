import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/operation_button.dart';
import '../services/ios_reminder_link_platform.dart';
import '../services/notification_profile_controller.dart';
import 'ios_reminder_link_setup.dart';

class IosReminderLinkSettings extends StatefulWidget {
  const IosReminderLinkSettings({super.key, required this.profile});
  final NotificationProfileController profile;

  @override
  State<IosReminderLinkSettings> createState() =>
      _IosReminderLinkSettingsState();
}

class _IosReminderLinkSettingsState extends State<IosReminderLinkSettings> {
  bool _busy = false;
  String? _message;
  final _receipt = TextEditingController();
  bool _showReceipt = false;

  @override
  void initState() {
    super.initState();
    _run(() async {
      await widget.profile.reminderLink.initialize();
      await widget.profile.reconcileFromRepositories();
    });
  }

  @override
  void dispose() {
    _receipt.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on FormatException {
      if (mounted) {
        setState(() => _message = 'データ形式または URL の長さを確認してください。');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = '処理を完了できませんでした。設定と LINK STATUS を確認してください。');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(String raw) async {
    final link = widget.profile.reminderLink;
    final data = jsonDecode(raw);
    if (data is! Map) throw const FormatException();
    if (link.enabled && !link.belongsTo(widget.profile.profileId)) {
      throw StateError('Notification profile changed.');
    }
    if (link.enabled) await widget.profile.reconcileFromRepositories();
    final confirmed = switch (data['status']) {
      'error' || 'cancel' when data['requestId'] is String =>
        await link.acknowledgeFailure(
          data['requestId'] as String,
          data['status'] as String,
        ),
      _ => await link.acknowledge(raw, widget.profile.handoffNativeReminder),
    };
    if (!confirmed) throw const FormatException();
    _receipt.clear();
  }

  Uri get _base => Uri.base.resolve('./');

  @override
  Widget build(BuildContext context) {
    final link = widget.profile.reminderLink;
    return ListenableBuilder(
      listenable: Listenable.merge([link, widget.profile.googleCalendar]),
      builder: (context, _) {
        final flight = link.flight;
        final googleMode = widget.profile.googleCalendar.value['mode'];
        final googleActive = googleMode == 'google' || googleMode == 'draining';
        final profileChanged =
            link.enabled && !link.belongsTo(widget.profile.profileId);
        final enabled =
            !_busy && !link.busy && supportsIosReminderLink && !profileChanged;
        return ExpansionTile(
          title: const Text('NOTIFICATION DELIVERY'),
          children: [
            RadioGroup<bool>(
              groupValue: googleActive ? null : link.enabled,
              onChanged: (value) {
                if (value == true && !googleActive) {
                  _run(() async {
                    await link.enable(widget.profile.profileId!);
                    await widget.profile.reconcileFromRepositories();
                  });
                } else if (value == false) {
                  _run(() async {
                    if (googleActive) {
                      await widget.profile.googleRequest(
                        'mode',
                        'PUT',
                        body: {'mode': 'push'},
                      );
                    } else {
                      await link.returnToPush();
                    }
                  });
                }
              },
              child: Column(
                children: [
                  RadioListTile(
                    value: false,
                    enabled:
                        (enabled || googleMode == 'google' && !_busy) &&
                        flight == null &&
                        googleMode != 'draining',
                    title: const Text('WEB PUSH'),
                  ),
                  RadioListTile(
                    value: true,
                    enabled:
                        enabled &&
                        !googleActive &&
                        widget.profile.configured &&
                        link.setupVerified &&
                        flight == null &&
                        !link.returningToPush,
                    title: const Text('iOS REMINDER LINK'),
                  ),
                ],
              ),
            ),
            ExpansionTile(
              title: const Text('SETUP GUIDE'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(iosReminderLinkSetup),
                ),
              ],
            ),
            ListTile(
              title: const Text('LINK STATUS'),
              subtitle: Text(
                '${link.status}\n同期対象 ${link.pending.length} 件'
                '${link.returningToPush ? ' · ネイティブ側の削除待ち' : ''}',
              ),
            ),
            if (profileChanged)
              const Text('通知プロファイルが変わりました。元のプロファイルを復旧して同期を続けてください。'),
            if (!supportsIosReminderLink)
              const Text('ショートカットの実行には iPhone または iPad が必要です。'),
            if (link.enabled && link.pending.isNotEmpty)
              const Text('変更は同期待ちです。アプリを閉じている間は同期されません。'),
            OperationButton(
              text: 'TEST REMINDER',
              icon: Icons.notifications_outlined,
              onPressed: enabled && flight == null
                  ? () => _run(() async {
                      await link.prepare(_base, test: true);
                    })
                  : null,
            ),
            OperationButton(
              text: 'SYNC PENDING REMINDERS',
              icon: Icons.sync,
              onPressed:
                  enabled && !googleActive && flight == null && link.enabled
                  ? () => _run(() async {
                      await widget.profile.reconcileFromRepositories();
                      await link.prepare(_base);
                    })
                  : null,
            ),
            TextButton(
              onPressed: enabled && flight == null && link.hasTests
                  ? () => _run(() async {
                      await link.prepare(_base, cleanupTest: true);
                    })
                  : null,
              child: const Text('CLEAN UP TEST REMINDERS'),
            ),
            if (flight != null) ...[
              OperationButton(
                text: 'OPEN SHORTCUT',
                icon: Icons.open_in_new,
                onPressed: enabled
                    ? () => openReminderShortcut(
                        Uri.parse(flight['url'] as String),
                      )
                    : null,
              ),
              const Text('Shortcuts の結果ページで結果をコピーし、ホーム画面の OR-APP に戻って貼り付けます。'),
              TextButton(
                onPressed: enabled
                    ? () => _run(() async {
                        final data = await Clipboard.getData('text/plain');
                        await _accept(data?.text ?? '');
                      })
                    : null,
                child: const Text('IMPORT SHORTCUT RESULT'),
              ),
              TextButton(
                onPressed: enabled
                    ? () => setState(() => _showReceipt = !_showReceipt)
                    : null,
                child: const Text('結果を手動で貼り付ける'),
              ),
              if (_showReceipt) ...[
                TextField(controller: _receipt, maxLines: 3),
                TextButton(
                  onPressed: enabled
                      ? () => _run(() => _accept(_receipt.text))
                      : null,
                  child: const Text('結果を照合'),
                ),
              ],
              TextButton(
                onPressed: enabled
                    ? () => _run(() async {
                        await link.acknowledgeFailure(
                          flight['requestId'] as String,
                          'cancel',
                        );
                      })
                    : null,
                child: const Text('結果が返らない場合に待機を終了'),
              ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_message case final message?) Text(message),
          ],
        );
      },
    );
  }
}
