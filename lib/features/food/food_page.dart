import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/theme/app_spacing.dart';

import '../../core/widgets/operation_description.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/section_header.dart';

import 'widgets/food_history_button.dart';
import 'widgets/food_feature_chrome.dart';
import 'widgets/food_manual_card.dart';
import 'widgets/food_sync_card.dart';
import 'widgets/food_vfd_back_button.dart';
import 'widgets/food_design.dart';
import 'widgets/food_summary_card.dart';
import 'models/food_summary_state.dart';
import '../../core/engine/food_summary.dart';
import 'food_catalog_page.dart';
import 'food_entry_page.dart';
import 'food_history_page.dart';
import '../coffee/coffee_lab.dart';
import '../../core/services/daily_state_restore_service.dart';
import '../report_sync/models/report_sync_envelope.dart';
import '../report_sync/pages/report_sync_exchange_page.dart';
import '../themes/base_camp/base_camp_facility_entry_page.dart';
import '../themes/base_camp/base_camp_presentation.dart';

class FoodPage extends StatefulWidget {
  const FoodPage({super.key});

  @override
  State<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends State<FoodPage> {
  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.maybeOf(context)?.screen == BaseCampScreen.food) {
      return _buildBaseCampEntry(context);
    }
    if (PresentationCapabilities.staticAppBarOf(context)) {
      return _buildClassicEntry(context);
    }
    return FoodFeatureScaffold(
      appBar: foodFeatureAppBar(
        title: 'FOOD',
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const FoodVfdBackButton())
            : null,
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(icon: Icons.edit_note, title: 'MANUAL ENTRY'),

            AppSpacing.gapSM,

            OperationDescription(
              text:
                  '食品を検索または手入力して\n'
                  '食事を記録します。',
            ),

            AppSpacing.gapMD,

            const FoodManualCard(),

            AppSpacing.gapXL,

            SectionHeader(icon: Icons.history, title: 'RECORD'),

            AppSpacing.gapSM,

            OperationDescription(
              text:
                  '過去の食事履歴を\n'
                  '確認・編集できます。',
            ),

            AppSpacing.gapMD,

            const FoodHistoryButton(),

            AppSpacing.gapXL,

            const SectionHeader(
              icon: Icons.restaurant_menu,
              title: 'FOOD DATABASE',
            ),

            AppSpacing.gapSM,

            const OperationDescription(
              text: '食品・商品情報と栄養データを登録し、\n食事記録で再利用できます。',
            ),

            AppSpacing.gapMD,

            OperationCard(
              transparentSurface: true,
              child: OperationButton(
                icon: Icons.storage_outlined,
                text: 'OPEN FOOD DATABASE',
                frostedGradient: true,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FoodCatalogPage()),
                ),
              ),
            ),

            AppSpacing.gapXL,

            const SectionHeader(icon: Icons.sync, title: 'REPORT SYNC'),

            AppSpacing.gapSM,

            const OperationDescription(text: 'ChatGPTから\n食事記録を取り込みます。'),

            AppSpacing.gapMD,

            const FoodSyncCard(),
            AppSpacing.gapXL,
            _coffeeEntry(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseCampEntry(BuildContext context) =>
      _FoodBaseCampEntry(coffeeEntry: _coffeeEntry(context));

  Widget _buildClassicEntry(BuildContext context) => Theme(
    data: foodPantryTheme(Theme.of(context)),
    child: Scaffold(
      backgroundColor: foodPantryBackground,
      appBar: operationAppBar(
        context,
        centerTitle: true,
        title: const Text('FOOD'),
        leading: Navigator.canPop(context) ? const ClassicBackButton() : null,
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text(
            'MODERN PANTRY',
            style: TextStyle(color: foodPantrySecondary, letterSpacing: 1.5),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<FoodSummary?>(
            valueListenable: foodSummaryNotifier,
            builder: (_, summary, __) => summary == null
                ? const SizedBox.shrink()
                : FoodSummaryCard(summary: summary),
          ),
          const SizedBox(height: 8),
          FoodMenuCard(
            title: 'FOOD ENTRY',
            description: '食品を検索または手入力して、食事を記録します。',
            icon: Icons.edit_note,
            classic: true,
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const FoodEntryPage()),
            ),
          ),
          const SizedBox(height: 8),
          FoodMenuCard(
            title: 'RECORD',
            description: '保存済みの食事履歴を確認・編集します。',
            icon: Icons.history,
            classic: true,
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const FoodHistoryPage()),
            ),
          ),
          const SizedBox(height: 8),
          FoodMenuCard(
            title: 'FOOD DATABASE',
            description: '食品・商品情報と栄養データを登録して再利用します。',
            icon: Icons.storage_outlined,
            classic: true,
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const FoodCatalogPage()),
            ),
          ),
          const SizedBox(height: 8),
          FoodMenuCard(
            title: 'SYNC FOOD',
            description: 'ChatGPTから食事記録を取り込みます。',
            icon: Icons.sync,
            classic: true,
            onPressed: () => _openFoodSync(context),
          ),
          const SizedBox(height: 8),
          FoodMenuCard(
            title: 'COFFEE LAB',
            description: 'コーヒーの抽出、豆の管理、テイスティング記録。',
            icon: Icons.coffee_outlined,
            classic: true,
            onPressed: () => _openCoffee(context),
          ),
        ],
      ),
    ),
  );

  Widget _coffeeEntry(BuildContext context) {
    final controller = CoffeeScope.maybeOf(context);
    return OperationButton(
      icon: Icons.coffee_outlined,
      text: 'COFFEE LAB',
      onPressed: controller == null
          ? null
          : () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => CoffeeLabPage(controller: controller),
              ),
            ),
    );
  }

  Future<void> _openFoodSync(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => const ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          presentation: ReportSyncPresentationVariant.food,
        ),
      ),
    );
    await DailyStateRestoreService.restore(force: true);
  }

  void _openCoffee(BuildContext context) {
    final controller = CoffeeScope.maybeOf(context);
    if (controller == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => CoffeeLabPage(controller: controller)),
    );
  }
}

class _FoodBaseCampEntry extends StatefulWidget {
  const _FoodBaseCampEntry({required this.coffeeEntry});
  final Widget coffeeEntry;

  @override
  State<_FoodBaseCampEntry> createState() => _FoodBaseCampEntryState();
}

class _FoodBaseCampEntryState extends State<_FoodBaseCampEntry> {
  static const _key = 'foodFacilityPresentation';
  bool _illustration = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _illustration = prefs.getBool(_key) ?? false;
        _loaded = true;
      });
    });
  }

  Future<void> _toggle() async {
    final next = !_illustration;
    setState(() => _illustration = next);
    await (await SharedPreferences.getInstance()).setBool(_key, next);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: foodFieldTheme(Theme.of(context)),
    child: Scaffold(
      backgroundColor: foodFieldBackground,
      appBar: AppBar(
        backgroundColor: foodFieldHeader,
        foregroundColor: const Color(0xffe5dbc2),
        title: const Text('FOOD'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: GestureDetector(
              onTap: _loaded ? _toggle : null,
              child: AnimatedCrossFade(
                duration: const Duration(milliseconds: 200),
                firstChild: _facilityImage(),
                secondChild: Container(
                  decoration: BoxDecoration(
                    color: foodFieldPanel,
                    border: Border.all(color: foodFieldBorder),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const FoodFacilityIllustration(),
                ),
                crossFadeState: _illustration
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
              ),
            ),
          ),
          ValueListenableBuilder<FoodSummary?>(
            valueListenable: foodSummaryNotifier,
            builder: (_, summary, __) => summary == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: FoodSummaryCard(summary: summary),
                  ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
              children: [
                FoodMenuCard(
                  title: 'FOOD ENTRY',
                  description: '食品を検索または手入力して、食事を記録します。',
                  icon: Icons.edit_note,
                  child: const FoodManualCard(),
                ),
                const SizedBox(height: 8),
                FoodMenuCard(
                  title: 'RECORD',
                  description: '保存済みの食事履歴を確認・編集します。',
                  icon: Icons.history,
                  child: const FoodHistoryButton(),
                ),
                const SizedBox(height: 8),
                FoodMenuCard(
                  title: 'FOOD DATABASE',
                  description: '食品・商品情報と栄養データを登録して再利用します。',
                  icon: Icons.storage_outlined,
                  child: OperationButton(
                    icon: Icons.storage_outlined,
                    text: 'OPEN',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const FoodCatalogPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FoodMenuCard(
                  title: 'SYNC FOOD',
                  description: 'ChatGPTから食事記録を取り込みます。',
                  icon: Icons.sync,
                  child: const FoodSyncCard(),
                ),
                const SizedBox(height: 8),
                FoodMenuCard(
                  title: 'COFFEE LAB',
                  description: 'コーヒーの抽出、豆の管理、テイスティング記録。',
                  icon: Icons.coffee_outlined,
                  child: widget.coffeeEntry,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _facilityImage() => ClipRRect(
    borderRadius: BorderRadius.circular(5),
    child: AspectRatio(
      aspectRatio: 336 / 151,
      child: Image.asset(baseCampFoodEntryAsset, fit: BoxFit.cover),
    ),
  );
}
