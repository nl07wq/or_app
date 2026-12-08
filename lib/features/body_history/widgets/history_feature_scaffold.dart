import 'package:flutter/material.dart';

import '../../../core/widgets/operation_app_bar.dart';

import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/presentation_capabilities.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import 'history_data_vault_background.dart';
import 'history_memory_module_title.dart';

class HistoryFeatureScaffold extends StatefulWidget {
  const HistoryFeatureScaffold({
    super.key,
    required this.title,
    required this.body,
    this.leading,
    this.actions,
  });
  final String title;
  final Widget body;
  final Widget? leading;
  final List<Widget>? actions;

  /// Test-only switch for deterministic widget tests. Production always uses
  /// the 36-second DATA VAULT cadence.
  static bool debugDisableAmbientAnimation = false;
  @override
  State<HistoryFeatureScaffold> createState() => _HistoryFeatureScaffoldState();
}

class _HistoryFeatureScaffoldState extends State<HistoryFeatureScaffold>
    with TickerProviderStateMixin {
  AnimationController? _controller;
  final Stopwatch _clock = Stopwatch();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!PresentationCapabilities.decorationsOf(context)) {
      _controller?.dispose();
      _controller = null;
      _clock.stop();
      return;
    }
    _clock.start();
    final controller = _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    );
    final animate =
        !HistoryFeatureScaffold.debugDisableAmbientAnimation &&
        !BaseCampPresentation.isActive(context);
    if (animate && !controller.isAnimating) {
      controller.repeat();
    } else if (!animate && controller.isAnimating) {
      controller.stop();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isBaseCamp = BaseCampPresentation.isActive(context);
    final controller = _controller;
    final scaffold = Scaffold(
      backgroundColor: isBaseCamp ? null : Colors.transparent,
      appBar: operationAppBar(
        context,
        backgroundColor: isBaseCamp ? null : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: widget.leading,
        actions: widget.actions,
        title: isBaseCamp || PresentationCapabilities.staticAppBarOf(context)
            ? Text(widget.title)
            : HistoryMemoryModuleTitle(
                variant: HistoryTitleVariant.memoryModule,
                seconds: controller == null
                    ? 0
                    : _clock.elapsedMicroseconds /
                          Duration.microsecondsPerSecond,
                label: widget.title,
              ),
      ),
      body: widget.body,
    );
    if (isBaseCamp) {
      return BaseCampRetroTerminalScreen(
        screenKey: 'history-feature',
        child: scaffold,
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(
        extensions: [
          ...Theme.of(context).extensions.values,
          const OperationSurfaceTheme(useDashboardGlass: true),
        ],
        chipTheme: Theme.of(context).chipTheme.copyWith(
          backgroundColor: const Color(0xff14222f).withValues(alpha: .19),
          selectedColor: const Color(0xff3a526c).withValues(alpha: .48),
          side: BorderSide(
            color: const Color(0xff678ba7).withValues(alpha: .28),
          ),
        ),
      ),
      child: controller == null
          ? scaffold
          : AnimatedBuilder(
              animation: controller,
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  HistoryDataVaultBackground(
                    seconds:
                        _clock.elapsedMicroseconds /
                        Duration.microsecondsPerSecond,
                  ),
                  scaffold,
                ],
              ),
            ),
    );
  }
}
