import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/widgets/operation_button.dart';
import '../services/notification_profile_controller.dart';

class NotificationCompatibilityTests extends StatefulWidget {
  const NotificationCompatibilityTests({super.key, required this.profile});

  final NotificationProfileController profile;

  @override
  State<NotificationCompatibilityTests> createState() =>
      _NotificationCompatibilityTestsState();
}

class _NotificationCompatibilityTestsState
    extends State<NotificationCompatibilityTests> {
  static const _variants = {
    'A': 'CURRENT PRODUCTION',
    'B': 'MINIMAL WEB PUSH',
    'C': 'UNIQUE NOTIFICATION',
    'D': 'NORMAL ALERT',
  };

  bool _delayed = false;
  bool _busy = false;
  String? _message;
  List<Map<String, dynamic>> _tests = [];

  Future<void> _run({String? variant}) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (variant != null) {
        await widget.profile.sendDiagnostic(variant, delayed: _delayed);
        if (!mounted) return;
        setState(() => _message = 'TEST $variant queued on the server.');
      }
      final tests = await widget.profile.readDiagnostics();
      if (mounted) setState(() => _tests = tests);
    } catch (error) {
      if (!mounted) return;
      final detail = error.toString();
      setState(
        () => _message = switch (detail) {
          _ when detail.contains('diagnostic_busy') =>
            'A test is pending or was just queued. Wait and try again.',
          _
              when detail.contains('diagnostic_subscription_required') ||
                  detail.contains('Enable notifications') =>
            'Enable notifications for this installation first.',
          _ when detail.contains('active push worker') =>
            'The push worker update is unavailable. Reopen OR-APP and try again.',
          _ =>
            'The diagnostic request failed. Refresh test results before retrying.',
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _time(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value).toLocal().toString()
      : '—';

  String _result(Object? value) => switch (value) {
    null => 'queued on server',
    'dispatch_interrupted' => 'dispatch incomplete',
    'provider_accepted' => 'provider accepted',
    'provider_rejected' => 'provider rejected',
    'transport_exception' => 'transport exception',
    'encryption_signing_failed' => 'encryption/signing failed',
    'push_error' => 'legacy push error (details unavailable)',
    _ => value.toString(),
  };

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('NOTIFICATION COMPATIBILITY TESTS'),
    onExpansionChanged: (expanded) {
      if (expanded && widget.profile.configured && !_busy) _run();
    },
    children: [
      if (!widget.profile.configured)
        const Text('Set up the notification profile to send a test.')
      else ...[
        SwitchListTile(
          title: const Text('Send after 60 seconds'),
          subtitle: const Text(
            'You can then close OR-APP and lock the iPhone.',
          ),
          value: _delayed,
          onChanged: _busy ? null : (value) => setState(() => _delayed = value),
        ),
        for (final entry in _variants.entries)
          OperationButton(
            text: 'TEST ${entry.key} — ${entry.value}',
            icon: Icons.notifications_outlined,
            onPressed: _busy ? null : () => _run(variant: entry.key),
          ),
        TextButton(
          onPressed: _busy ? null : () => _run(),
          child: const Text('REFRESH TEST RESULTS'),
        ),
      ],
      if (_busy) const LinearProgressIndicator(),
      if (_message case final message?) Text(message),
      for (final test in _tests)
        ListTile(
          title: Text('TEST ${test['variant']} · ${_result(test['result'])}'),
          subtitle: SelectableText(
            [
              'ID ${test['id']}',
              'Scheduled ${_time(test['scheduledAt'])}',
              'Dispatched ${_time(test['dispatchedAt'])}',
              if (test['httpStatus'] case final int status) 'HTTP $status',
              if (test['reason'] case final String reason) 'Reason $reason',
              'Device receipt requires independent confirmation',
              if (test['receipt'] case final Map<String, dynamic> receipt) ...[
                'Worker ${_time(receipt['handledAt'])} · ${receipt['result']}',
                '${receipt['title']} ${jsonEncode(receipt['options'])}',
              ] else
                'Worker receipt unavailable',
            ].join('\n'),
          ),
        ),
      const Padding(
        padding: EdgeInsets.all(12),
        child: SelectableText(
          'Record the result for each device:\n'
          'A  iPhone PASS/FAIL · WATCH FIT 4 PASS/FAIL\n'
          'B  iPhone PASS/FAIL · WATCH FIT 4 PASS/FAIL\n'
          'C  iPhone PASS/FAIL · WATCH FIT 4 PASS/FAIL\n'
          'D  iPhone PASS/FAIL · WATCH FIT 4 PASS/FAIL',
        ),
      ),
    ],
  );
}
