import 'package:web/web.dart' as web;

/// Called synchronously from the explicit authorization gesture.
String launchGoogleAuthorization(Uri uri) {
  web.Window? context;
  try {
    context = web.window.open('about:blank', '_blank');
    if (context == null || context == web.window) return 'blocked';
    // Detach before the new context loads any external content.
    context.opener = null;
    context.location.replace(uri.toString());
    return 'requested';
  } catch (_) {
    if (context != null && context != web.window) context.close();
    return 'failed';
  }
}
