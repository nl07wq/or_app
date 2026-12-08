import 'package:flutter/widgets.dart';

/// Route-wide presentation policy, including routes opened above the current
/// page. Functional animation and platform accessibility are independent.
class PresentationCapabilities extends InheritedWidget {
  const PresentationCapabilities({
    super.key,
    required this.decorativeEffects,
    this.staticAppBar = false,
    required super.child,
  });

  final bool decorativeEffects;
  final bool staticAppBar;

  static bool decorationsOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PresentationCapabilities>()
          ?.decorativeEffects ??
      true;

  static bool staticAppBarOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PresentationCapabilities>()
          ?.staticAppBar ??
      false;

  @override
  bool updateShouldNotify(PresentationCapabilities oldWidget) =>
      decorativeEffects != oldWidget.decorativeEffects ||
      staticAppBar != oldWidget.staticAppBar;
}
