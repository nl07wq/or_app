import 'package:flutter/widgets.dart';

/// Route-wide presentation policy, including routes opened above the current
/// page. Functional animation and platform accessibility are independent.
class PresentationCapabilities extends InheritedWidget {
  const PresentationCapabilities({
    super.key,
    required this.decorativeEffects,
    required super.child,
  });

  final bool decorativeEffects;

  static bool decorationsOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PresentationCapabilities>()
          ?.decorativeEffects ??
      true;

  @override
  bool updateShouldNotify(PresentationCapabilities oldWidget) =>
      decorativeEffects != oldWidget.decorativeEffects;
}
