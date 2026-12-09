import 'package:web/web.dart' as web;

bool get supportsIosReminderLink {
  final navigator = web.window.navigator;
  return RegExp(r'iPhone|iPad|iPod').hasMatch(navigator.userAgent) ||
      (navigator.platform == 'MacIntel' && navigator.maxTouchPoints > 1);
}

void openReminderShortcut(Uri url) =>
    web.window.location.assign(url.toString());
