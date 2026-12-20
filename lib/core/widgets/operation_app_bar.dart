import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/coffee/coffee_lab.dart';
import 'global_touch_ripple.dart';
import 'presentation_capabilities.dart';

/// Applies CLASSIC chrome while retaining each route's toolbar and actions.
AppBar operationAppBar(
  BuildContext context, {
  Key? key,
  Widget? title,
  Widget? leading,
  List<Widget>? actions,
  double? classicActionsWidth,
  Widget? flexibleSpace,
  bool? centerTitle,
  bool automaticallyImplyLeading = true,
  double? leadingWidth,
  double? titleSpacing,
  double? toolbarHeight,
  Color? backgroundColor,
  Color? foregroundColor,
  Color? shadowColor,
  Color? surfaceTintColor,
  double? elevation,
  double? scrolledUnderElevation,
  bool forceMaterialTransparency = false,
}) {
  final classic = PresentationCapabilities.staticAppBarOf(context);
  if (classic) {
    if (leading case ActionableBackButton(:final onPressed)) {
      leading = ClassicBackButton(onPressed: onPressed);
    } else if (leading == null &&
        automaticallyImplyLeading &&
        (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)) {
      leading = const ClassicBackButton();
    }
    if (title case Text(:final data?)) {
      // Keep the title centered across the viewport while making equal
      // room on either side for the wider of the two control groups.
      final baseTheme = AppBarTheme.of(context);
      final gap =
          titleSpacing ??
          baseTheme.titleSpacing ??
          NavigationToolbar.kMiddleSpacing;
      final leadingExtent = leading == null
          ? 0.0
          : (leadingWidth ?? baseTheme.leadingWidth ?? kToolbarHeight);
      final actionsExtent =
          classicActionsWidth ?? 48.0 * (actions?.length ?? 0);
      flexibleSpace = SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: gap + math.max(leadingExtent, actionsExtent),
          ),
          child: Builder(
            builder: (context) => coffeeToolbarTitle(
              context,
              Center(
                child: IgnorePointer(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        data,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          inherit: false,
                          fontFamily: 'IBMPlexMono',
                          fontFamilyFallback: ['MPlus1Code'],
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )!,
          ),
        ),
      );
      title = null;
    }
  }
  return AppBar(
    key: key,
    title: title == null && classic ? null : coffeeToolbarTitle(context, title),
    leading: leading,
    actions: actions,
    flexibleSpace: flexibleSpace,
    centerTitle: classic ? true : centerTitle,
    automaticallyImplyLeading: automaticallyImplyLeading,
    leadingWidth: leadingWidth,
    titleSpacing: titleSpacing,
    toolbarHeight: toolbarHeight,
    backgroundColor: backgroundColor,
    foregroundColor: foregroundColor,
    shadowColor: shadowColor,
    surfaceTintColor: surfaceTintColor,
    elevation: elevation,
    scrolledUnderElevation: scrolledUnderElevation,
    forceMaterialTransparency: forceMaterialTransparency,
  );
}

class ClassicBackButton extends StatelessWidget {
  const ClassicBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onPressed: onPressed ?? () => Navigator.maybePop(context),
    icon: classicBackGlyph,
  ).actionableFeedback(role: ActionableFeedbackRole.exit);
}

/// Kept separate for routes with a custom exit callback or enabled state.
const classicBackGlyph = ExcludeSemantics(
  child: Text(
    '◀',
    textDirection: TextDirection.ltr,
    style: TextStyle(
      inherit: false,
      color: Colors.white,
      fontSize: 24,
      fontFamily: 'ClassicBackSymbol',
    ),
  ),
);
