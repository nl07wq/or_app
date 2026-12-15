import 'package:flutter/material.dart';

import '../../themes/base_camp/widgets/base_camp_save_terminal.dart';

import '../../../core/widgets/presentation_capabilities.dart';

import '../../../core/widgets/operation_app_bar.dart';

import '../../../core/widgets/operation_card.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import 'food_ambient_comparison.dart';
import 'food_vfd_scale_display_title.dart';
import 'food_design.dart';
import 'food_supply_v13.dart';

/// Feature-local FOOD chrome. It keeps one shared Continuous Circulation
/// world behind each FOOD route while allowing each route to retain its
/// existing navigation and content composition.
class FoodFeatureScaffold extends StatelessWidget {
  const FoodFeatureScaffold({
    super.key,
    required this.appBar,
    required this.body,
    this.floatingActionButton,
    this.supply = false,
  });

  final PreferredSizeWidget appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final bool supply;

  @override
  Widget build(BuildContext context) {
    final baseCamp = BaseCampPresentation.isActive(context);
    final classic =
        !baseCamp && PresentationCapabilities.staticAppBarOf(context);
    final showAmbient =
        !baseCamp && PresentationCapabilities.decorationsOf(context);
    final appBarHeight =
        appBar.preferredSize.height + MediaQuery.paddingOf(context).top;
    final base = Theme.of(context);
    if (baseCamp && supply) {
      return Theme(
        data: foodSupplyTheme(base),
        child: Scaffold(
          backgroundColor: supplyBackground,
          appBar: appBar,
          body: body,
        ),
      );
    }
    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (showAmbient)
            const RepaintBoundary(child: FoodAmbientComparison()),
          Padding(
            padding: EdgeInsets.only(top: appBarHeight),
            child: body,
          ),
        ],
      ),
    );
    if (baseCamp) return Theme(data: foodFieldTheme(base), child: scaffold);
    if (classic) return Theme(data: foodPantryTheme(base), child: scaffold);
    return Theme(
      data: base.copyWith(
        extensions: <ThemeExtension<dynamic>>[
          OperationSurfaceTheme(
            useDashboardGlass: !baseCamp,
            useClassicTerminal: baseCamp,
          ),
        ],
      ),
      child: scaffold,
    );
  }
}

PreferredSizeWidget foodFeatureAppBar({
  required String title,
  Widget? leading,
  List<Widget>? actions,
  FoodVfdScaleDisplayMode mode = FoodVfdScaleDisplayMode.normal,
  bool automaticallyImplyLeading = false,
  bool saveFeedback = false,
}) => _FoodFeatureAppBar(
  title: title,
  leading: leading,
  actions: actions,
  mode: mode,
  automaticallyImplyLeading: automaticallyImplyLeading,
  saveFeedback: saveFeedback,
);

class _FoodFeatureAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _FoodFeatureAppBar({
    required this.title,
    required this.leading,
    required this.actions,
    required this.mode,
    required this.automaticallyImplyLeading,
    required this.saveFeedback,
  });

  final String title;
  final Widget? leading;
  final List<Widget>? actions;
  final FoodVfdScaleDisplayMode mode;
  final bool automaticallyImplyLeading;
  final bool saveFeedback;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final baseCamp = BaseCampPresentation.isActive(context);
    return operationAppBar(
      context,
      centerTitle: true,
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      actions: actions,
      backgroundColor: baseCamp ? null : const Color(0xCC0D1219),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      title: baseCamp || PresentationCapabilities.staticAppBarOf(context)
          ? (saveFeedback
                ? baseCampSaveTitle(
                    context,
                    BaseCampSaveModule.food,
                    Text(title),
                  )
                : Text(title))
          : FoodVfdScaleDisplayTitle(label: title, mode: mode),
    );
  }
}
