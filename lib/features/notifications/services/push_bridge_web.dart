@JS()
library;

// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';

@JS('orAppPush.permission')
external JSString _permission();
@JS('orAppPush.timeZone')
external JSString _timeZone();
@JS('orAppPush.randomToken')
external JSString _randomToken(JSNumber bytes);
@JS('orAppPush.subscribe')
external JSPromise<JSString> _subscribe(JSString vapidPublicKey);
@JS('orAppPush.request')
external JSPromise<JSString> _request(
  JSString url,
  JSString method,
  JSString? token,
  JSString? body,
);
@JS('orAppPush.wallTimeToEpoch')
external JSNumber _wallTimeToEpoch(
  JSString localDate,
  JSString localTime,
  JSString timeZone,
);
@JS('orAppPush.serviceWorkerState')
external JSPromise<JSString> _serviceWorkerState();

@JS('orAppPush.prepareDiagnostics')
external JSPromise<JSBoolean> _prepareDiagnostics();
@JS('orAppPush.diagnosticReceipt')
external JSPromise<JSString> _diagnosticReceipt(JSString variant);

class PushBridge {
  const PushBridge();
  String permission() => _permission().toDart;
  String timeZone() => _timeZone().toDart;
  String randomToken([int bytes = 32]) => _randomToken(bytes.toJS).toDart;
  Future<String> subscribe(String vapidPublicKey) async =>
      (await _subscribe(vapidPublicKey.toJS).toDart).toDart;
  Future<String> request(
    String url,
    String method, {
    String? token,
    String? body,
  }) async => (await _request(
    url.toJS,
    method.toJS,
    token?.toJS,
    body?.toJS,
  ).toDart).toDart;
  int wallTimeToEpoch(String localDate, String localTime, String timeZone) =>
      _wallTimeToEpoch(localDate.toJS, localTime.toJS, timeZone.toJS).toDartInt;
  Future<String> serviceWorkerState() async =>
      (await _serviceWorkerState().toDart).toDart;
  Future<bool> prepareDiagnostics() async =>
      (await _prepareDiagnostics().toDart).toDart;
  Future<String> diagnosticReceipt(String variant) async =>
      (await _diagnosticReceipt(variant.toJS).toDart).toDart;
  Stream<void> get onlineEvents => html.window.onOnline.map((_) {});
}
