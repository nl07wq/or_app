import 'package:flutter/widgets.dart';

import '../../../core/theme/command_console_typography.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';

/// Retains the shared terminal frame on routes opened from Command Center.
class CommandConsoleScreen extends StatelessWidget {
  const CommandConsoleScreen({super.key, required this.child, this.screenKey});

  final Widget child;
  final String? screenKey;

  @override
  Widget build(BuildContext context) => BaseCampRetroTerminalScreen(
    screenKey: screenKey,
    child: BaseCampPresentation.isActive(context)
        ? CommandConsoleTypographyScope(child: child)
        : child,
  );
}
