import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/operation_description.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/loading/or_loading_surface.dart';
import '../../core/widgets/loading/or_loading_tokens.dart';
import '../training_analysis/pages/training_analysis_page.dart';
import '../themes/base_camp/base_camp_facility_entry_page.dart';
import '../themes/base_camp/base_camp_presentation.dart';

import 'widgets/training_history_button.dart';
import 'widgets/training_ambient_comparison.dart';
import 'widgets/training_dot_matrix_title.dart';
import 'widgets/training_led_back_button.dart';
import 'widgets/training_manual_card.dart';
import 'widgets/training_sync_card.dart';
import 'training_plan_import_page.dart';
import 'training_edit_page.dart';
import 'training_design.dart';

const _trainingEditDescription = 'トレーニングで使用する種目・器具を登録・編集・管理します。';

class TrainingPage extends StatefulWidget {
  const TrainingPage({super.key});

  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage> {
  var _backgroundReady = KineticBackgroundReadiness.isReady;
  var _backgroundFailed = false;
  var _preparationGeneration = 0;

  @override
  void initState() {
    super.initState();
    KineticFirstFrameInstrumentation.routeInit();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isBaseCampEntry || !PresentationCapabilities.decorationsOf(context)) {
      ++_preparationGeneration;
      _backgroundReady = false;
      _backgroundFailed = false;
      return;
    }
    if (_backgroundReady || _backgroundFailed) return;
    _prepareBackground();
  }

  bool get _isBaseCampEntry =>
      BaseCampPresentation.maybeOf(context)?.screen == BaseCampScreen.training;

  Future<void> _prepareBackground() async {
    final generation = ++_preparationGeneration;
    try {
      await KineticBackgroundReadiness.prepare(context);
      if (!mounted || generation != _preparationGeneration) return;
      setState(() => _backgroundReady = true);
      KineticFirstFrameInstrumentation.routePresentedWithReadyBackground();
    } catch (_) {
      if (!mounted || generation != _preparationGeneration) return;
      setState(() => _backgroundFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isBaseCampEntry) return _buildBaseCampEntry(context);
    if (PresentationCapabilities.staticAppBarOf(context)) {
      return _buildClassicEntry(context);
    }
    final mediaQuery = MediaQuery.of(context);
    final horizontalPadding = mediaQuery.size.width < 360 ? 4.0 : AppSpacing.lg;
    final contentTopPadding =
        mediaQuery.padding.top + kToolbarHeight + AppSpacing.lg;
    final showAmbient = PresentationCapabilities.decorationsOf(context);
    final classic = PresentationCapabilities.staticAppBarOf(context);
    if (showAmbient && !_backgroundReady && !_backgroundFailed) {
      return const Scaffold(
        backgroundColor: Color(0xff030914),
        body: OrLoadingSurface(
          scope: OrLoadingScope.fullscreen,
          title: 'PREPARING KINETIC ENGINE',
          subtitle: 'Preparing training ambient resources',
        ),
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(
        extensions: [
          ...Theme.of(context).extensions.values,
          const OperationSurfaceTheme(useDashboardGlass: true),
        ],
      ),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: operationAppBar(
          context,
          key: const ValueKey('training-page-transparent-appbar'),
          backgroundColor: classic ? null : Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leading: Navigator.canPop(context)
              ? (classic
                    ? const ClassicBackButton()
                    : const TrainingLedBackButton())
              : null,
          title: classic
              ? const Text('TRAINING')
              : const TrainingDotMatrixTitle(
                  titleKey: ValueKey('training-page-appbar-title'),
                ),
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // KINETIC ENGINE is a fixed viewport ambient. Its reference image
            // is authored at the matching portrait ratio, while only the
            // foreground content below scrolls.
            if (showAmbient)
              const TrainingAmbientComparison(
                variant: TrainingAmbientVariant.kineticEngine,
                optimizeKinetic: true,
              ),
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                contentTopPadding,
                horizontalPadding,
                AppSpacing.lg,
              ),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!showAmbient) AppSpacing.gapMD,
                      const SectionHeader(
                        icon: Icons.fitness_center,
                        title: 'MANUAL ENTRY',
                      ),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text:
                            '本日のトレーニング内容を\n'
                            '手動で記録します。',
                      ),
                      AppSpacing.gapMD,
                      const TrainingManualCard(),
                      AppSpacing.gapXL,
                      const SectionHeader(
                        icon: Icons.event_note_outlined,
                        title: 'PLAN',
                      ),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text: 'トレーニング記録をもとに、\n次回のプランを作成します。',
                      ),
                      AppSpacing.gapMD,
                      OperationButton(
                        icon: Icons.event_note_outlined,
                        text: 'TRAINING PLAN',
                        frostedGlass: true,
                        safeGlassTransparencyFactor: .70,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TrainingPlanImportPage(),
                          ),
                        ),
                      ),
                      AppSpacing.gapXL,
                      const SectionHeader(icon: Icons.history, title: 'RECORD'),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text:
                            '過去のトレーニング履歴を\n'
                            '確認・編集できます。',
                      ),
                      AppSpacing.gapMD,
                      const TrainingHistoryButton(),
                      AppSpacing.gapXL,
                      const SectionHeader(
                        icon: Icons.analytics_outlined,
                        title: 'ANALYSIS REPORT',
                      ),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text: 'トレーニング記録を選択して、\n分析レポートを作成・確認します。',
                      ),
                      AppSpacing.gapMD,
                      OperationButton(
                        icon: Icons.analytics_outlined,
                        text: 'TRAINING ANALYSIS REPORT',
                        frostedGlass: true,
                        safeGlassTransparencyFactor: .70,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TrainingAnalysisPage(),
                          ),
                        ),
                      ),
                      AppSpacing.gapXL,
                      const SectionHeader(
                        icon: Icons.edit_outlined,
                        title: 'TRAINING EDIT',
                      ),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text: _trainingEditDescription,
                      ),
                      AppSpacing.gapMD,
                      const _TrainingEditButton(),
                      AppSpacing.gapXL,
                      const SectionHeader(
                        icon: Icons.sync,
                        title: 'REPORT SYNC',
                      ),
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text: 'ChatGPTから\nトレーニング記録を取り込みます。',
                      ),
                      AppSpacing.gapMD,
                      const TrainingSyncCard(),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseCampEntry(BuildContext context) =>
      const _TrainingBaseCampEntry();

  Widget _buildClassicEntry(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      scaffoldBackgroundColor: trainingClassicBackground,
      colorScheme: Theme.of(context).colorScheme.copyWith(
        primary: trainingClassicBlue,
        surface: trainingClassicBackground,
      ),
    ),
    child: Scaffold(
      backgroundColor: trainingClassicBackground,
      appBar: operationAppBar(
        context,
        centerTitle: true,
        title: const Text('TRAINING'),
        leading: Navigator.canPop(context) ? const ClassicBackButton() : null,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          const Text(
            'MODERN FITNESS',
            style: TextStyle(color: trainingClassicMuted, letterSpacing: 1.4),
          ),
          const SizedBox(height: 10),
          TrainingClassicMenuCard(
            title: 'TRAINING ENTRY',
            description: '本日のトレーニング内容を記録します。',
            icon: Icons.fitness_center,
            child: const TrainingManualCard(),
          ),
          const SizedBox(height: 8),
          TrainingClassicMenuCard(
            title: 'PLAN',
            description: '記録をもとに次回のトレーニングプランを作成します。',
            icon: Icons.event_note_outlined,
            child: OperationButton(
              icon: Icons.event_note_outlined,
              text: 'PLAN',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TrainingPlanImportPage(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const TrainingClassicMenuCard(
            title: 'RECORD',
            description: '保存済みのトレーニング履歴を確認・編集します。',
            icon: Icons.history,
            child: TrainingHistoryButton(),
          ),
          const SizedBox(height: 8),
          TrainingClassicMenuCard(
            title: 'ANALYSIS REPORT',
            description: 'トレーニング記録を選択して分析します。',
            icon: Icons.analytics_outlined,
            child: OperationButton(
              icon: Icons.analytics_outlined,
              text: 'REPORT',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TrainingAnalysisPage()),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const TrainingClassicMenuCard(
            title: 'TRAINING EDIT',
            description: _trainingEditDescription,
            icon: Icons.edit_outlined,
            child: _TrainingEditButton(),
          ),
          const SizedBox(height: 8),
          const TrainingClassicMenuCard(
            title: 'SYNC TRAINING',
            description: 'ChatGPTからトレーニング記録を取り込みます。',
            icon: Icons.sync,
            child: TrainingSyncCard(),
          ),
        ],
      ),
    ),
  );
}

class _TrainingBaseCampEntry extends StatefulWidget {
  const _TrainingBaseCampEntry();

  @override
  State<_TrainingBaseCampEntry> createState() => _TrainingBaseCampEntryState();
}

class _TrainingBaseCampEntryState extends State<_TrainingBaseCampEntry> {
  static const _preferenceKey = 'trainingFacilityPresentation';
  bool _showImage = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadPresentation();
  }

  Future<void> _loadPresentation() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showImage = prefs.getBool(_preferenceKey) ?? false;
      _loaded = true;
    });
  }

  Future<void> _togglePresentation() async {
    final next = !_showImage;
    setState(() => _showImage = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_preferenceKey, next);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: trainingIndustrialBackground,
    appBar: AppBar(
      backgroundColor: trainingIndustrialBackground,
      foregroundColor: trainingIndustrialText,
      title: const Text('TRAINING'),
    ),
    body: LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Semantics(
              button: true,
              label: 'TRAINING facility presentation toggle',
              child: GestureDetector(
                onTap: _loaded ? _togglePresentation : null,
                child: AnimatedCrossFade(
                  duration: const Duration(milliseconds: 180),
                  firstChild: const TrainingFacilityPlate(),
                  secondChild: _facilityImage(),
                  crossFadeState: _showImage
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                12,
                4,
                12,
                MediaQuery.paddingOf(context).bottom + 20,
              ),
              child: TrainingIndustrialMenu(
                children: [
                  TrainingIndustrialAction(
                    title: 'TRAINING ENTRY',
                    description: '本日のトレーニング内容を記録します。',
                    child: const TrainingManualCard(),
                  ),
                  TrainingIndustrialAction(
                    title: 'PLAN',
                    description: '記録をもとに次回のプランを作成します。',
                    child: OperationButton(
                      icon: Icons.event_note_outlined,
                      text: 'PLAN',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TrainingPlanImportPage(),
                        ),
                      ),
                    ),
                  ),
                  const TrainingIndustrialAction(
                    title: 'RECORD',
                    description: '保存済みの履歴を確認・編集します。',
                    child: TrainingHistoryButton(),
                  ),
                  TrainingIndustrialAction(
                    title: 'ANALYSIS REPORT',
                    description: 'トレーニング記録を分析します。',
                    child: OperationButton(
                      icon: Icons.analytics_outlined,
                      text: 'REPORT',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TrainingAnalysisPage(),
                        ),
                      ),
                    ),
                  ),
                  const TrainingIndustrialAction(
                    title: 'TRAINING EDIT',
                    description: _trainingEditDescription,
                    child: _TrainingEditButton(),
                  ),
                  const TrainingIndustrialAction(
                    title: 'SYNC TRAINING',
                    description: 'ChatGPTからトレーニング記録を取り込みます。',
                    child: TrainingSyncCard(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _facilityImage() => ClipRRect(
    borderRadius: BorderRadius.circular(5),
    child: AspectRatio(
      aspectRatio: 16 / 9,
      child: Image.asset(baseCampTrainingEntryAsset, fit: BoxFit.cover),
    ),
  );
}

class _TrainingEditButton extends StatelessWidget {
  const _TrainingEditButton();

  @override
  Widget build(BuildContext context) => OperationButton(
    icon: Icons.edit_outlined,
    text: 'TRAINING EDIT',
    onPressed: () => Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const TrainingEditPage()),
    ),
  );
}
