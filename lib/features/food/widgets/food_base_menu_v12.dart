part of '../food_page.dart';

const _supplyText = Color(0xff3e4834);
const _supplyMuted = Color(0xff746b53);
const _supplyBorder = Color(0xff94876c);
const _supplyBarText = Color(0xffe5dec6);

class _FoodBaseCampEntry extends StatefulWidget {
  const _FoodBaseCampEntry({required this.onSync, required this.onCoffee});

  final VoidCallback onSync;
  final VoidCallback? onCoffee;

  @override
  State<_FoodBaseCampEntry> createState() => _FoodBaseCampEntryState();
}

class _FoodBaseCampEntryState extends State<_FoodBaseCampEntry> {
  static const _preference = 'foodFacilityPresentation';
  SharedPreferences? _preferences;
  bool _illustration = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _illustration = prefs.getBool(_preference) ?? false;
        _preferences = prefs;
      });
    });
  }

  Future<void> _toggle() async {
    final next = !_illustration;
    setState(() => _illustration = next);
    await _preferences!.setBool(_preference, next);
  }

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _quickWater() async {
    try {
      final date = (await const OperationDateService().current()).value;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      showDashboardQuickWaterInput(
        context,
        baseCampDate: date,
        fieldSupply: true,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('対象日を確認できませんでした。')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final readOnly = appInitializationController.value.isReadOnly;
    final base = Theme.of(context);
    const fallback = [
      'Arial',
      'Noto Sans JP',
      'Hiragino Sans',
      'Yu Gothic',
      'sans-serif',
    ];
    return Theme(
      data: base.copyWith(
        textTheme: ThemeData.light().textTheme.apply(
          fontFamily: 'Arial',
          fontFamilyFallback: fallback,
          bodyColor: _supplyText,
          displayColor: _supplyText,
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xffb7ab8d),
        appBar: AppBar(
          toolbarHeight: 56,
          backgroundColor: const Color(0xff424b37),
          foregroundColor: _supplyBarText,
          titleTextStyle: const TextStyle(
            fontFamily: 'Arial',
            color: _supplyBarText,
          ),
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          centerTitle: true,
          automaticallyImplyLeading: false,
          leading: Navigator.canPop(context)
              ? IconButton(
                  padding: const EdgeInsets.only(right: 6),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.maybePop(context),
                  icon: const _SupplyIcon(_SupplyGlyph.back),
                )
              : null,
          title: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'FOOD',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: 3,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'FIELD SUPPLY',
                style: TextStyle(fontSize: 9, height: 1, letterSpacing: 2),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('food-base-menu-scroll'),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 366 / 165,
                  child: Material(
                    key: const ValueKey('food-facility-bounds'),
                    color: const Color(0xff4d4b38),
                    clipBehavior: Clip.antiAlias,
                    shape: const RoundedRectangleBorder(
                      side: BorderSide(color: _supplyBorder),
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    child: Semantics(
                      label: _illustration
                          ? 'Show facility photo'
                          : 'Show facility illustration',
                      button: true,
                      enabled: _preferences != null,
                      child: InkWell(
                        onTap: _preferences == null ? null : _toggle,
                        child: AnimatedCrossFade(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          firstChild: Image.asset(
                            baseCampFoodEntryAsset,
                            fit: BoxFit.cover,
                          ),
                          secondChild: const _SupplyDepot(),
                          crossFadeState: _illustration
                              ? CrossFadeState.showSecond
                              : CrossFadeState.showFirst,
                          layoutBuilder: (top, topKey, bottom, bottomKey) =>
                              Stack(
                                fit: StackFit.expand,
                                children: [
                                  Positioned.fill(
                                    key: bottomKey,
                                    child: bottom,
                                  ),
                                  Positioned.fill(key: topKey, child: top),
                                ],
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<FoodSummary?>(
                  valueListenable: foodSummaryNotifier,
                  builder: (_, summary, _) => _SupplyNutrition(
                    summary,
                    onWater: readOnly ? null : _quickWater,
                  ),
                ),
                const SizedBox(height: 12),
                _SupplyMenuRow(
                  _SupplyGlyph.plus,
                  'FOOD ENTRY',
                  '食品を検索・入力して食事を記録',
                  readOnly ? null : () => _open(const FoodEntryPage()),
                ),
                const SizedBox(height: 8),
                _SupplyMenuRow(
                  _SupplyGlyph.history,
                  'RECORD',
                  '保存済みの食事履歴を確認・編集',
                  () => _open(const FoodHistoryPage()),
                ),
                const SizedBox(height: 8),
                _SupplyMenuRow(
                  _SupplyGlyph.list,
                  'FOOD DATABASE',
                  '食品・栄養情報の登録と管理',
                  () => _open(const FoodCatalogPage()),
                ),
                const SizedBox(height: 8),
                _SupplyMenuRow(
                  _SupplyGlyph.sync,
                  'SYNC FOOD',
                  '食事記録データの取り込み',
                  readOnly ? null : widget.onSync,
                ),
                const SizedBox(height: 8),
                _SupplyMenuRow(
                  _SupplyGlyph.coffee,
                  'COFFEE LAB',
                  'コーヒーの抽出・豆・味覚管理',
                  widget.onCoffee,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SupplyDepot extends StatelessWidget {
  const _SupplyDepot();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Coordinates are local to the illustration crop in the approved SVG.
      final sx = bounds.maxWidth / 286;
      final sy = bounds.maxHeight / 128;
      return Stack(
        fit: StackFit.expand,
        children: [
          SvgPicture.asset(
            'assets/design_reference/food_training_v1_1/food_supply_depot_artwork.svg',
            fit: BoxFit.fill,
            excludeFromSemantics: true,
          ),
          Positioned(
            left: (85 - 17) * sx,
            top: (173 - 64) * sy,
            width: 150 * sx,
            height: 16 * sy,
            child: Center(
              child: Text(
                'MESS HALL / SUPPLY DEPOT',
                style: TextStyle(
                  fontSize: 8 * sx,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xffe5dbc0),
                ),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _SupplyNutrition extends StatelessWidget {
  const _SupplyNutrition(this.summary, {required this.onWater});
  final FoodSummary? summary;
  final VoidCallback? onWater;

  static String _macro(double? value) =>
      value == null ? '—' : '${FoodNutritionFormatter.macro(value)} g';

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('food-daily-nutrition'),
    padding: const EdgeInsets.fromLTRB(11, 11, 11, 13),
    decoration: BoxDecoration(
      color: const Color(0xffe4dcc1),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: _supplyBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'DAILY NUTRITION REPORT',
          style: TextStyle(
            fontSize: 11,
            height: 14 / 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w600,
            color: Color(0xff6c624c),
          ),
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final value = summary == null
                          ? '—'
                          : MaterialLocalizations.of(
                              context,
                            ).formatDecimal(summary!.calories.round());
                      const number = TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      );
                      const unit = TextStyle(fontSize: 14, color: _supplyMuted);
                      final text = TextPainter(
                        text: TextSpan(
                          text: value,
                          style: DefaultTextStyle.of(
                            context,
                          ).style.merge(number),
                        ),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                      )..layout();
                      final inline =
                          text.width +
                              MediaQuery.textScalerOf(context).scale(32) <=
                          constraints.maxWidth;
                      text.dispose();
                      if (!inline) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(value, style: number),
                            const Text('kcal', style: unit),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(value, style: number),
                          const SizedBox(width: 4),
                          const Flexible(child: Text('kcal', style: unit)),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "TODAY'S INTAKE",
                    style: TextStyle(fontSize: 11, color: _supplyMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SupplyMacro(
                    'P',
                    _macro(summary?.protein),
                    const Color(0xff6c8054),
                  ),
                  const SizedBox(height: 4),
                  _SupplyMacro(
                    'F',
                    _macro(summary?.fat),
                    const Color(0xffb3985b),
                  ),
                  const SizedBox(height: 4),
                  _SupplyMacro(
                    'C',
                    _macro(summary?.carbohydrates),
                    const Color(0xff78918b),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Divider(height: 1, thickness: 1, color: Color(0xffb4a88b)),
        const SizedBox(height: 6),
        Row(
          children: [
            const _SupplyIcon(_SupplyGlyph.water, size: 16),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'WATER',
                style: TextStyle(fontSize: 12, color: _supplyMuted),
              ),
            ),
            Text(
              summary == null
                  ? '—'
                  : '${summary!.hydrationMl.toStringAsFixed(0)} mL',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const ValueKey('food-menu-water-add'),
              style: TextButton.styleFrom(
                foregroundColor: _supplyBarText,
                backgroundColor: const Color(0xff3e4834),
                minimumSize: const Size(56, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: onWater,
              child: const Text('＋ ADD', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SupplyMacro extends StatelessWidget {
  const _SupplyMacro(this.label, this.value, this.color);
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffcec5a8),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Row(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 22),
          width: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xffe9e1c7),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 3, right: 6),
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    ),
  );
}

class _SupplyMenuRow extends StatelessWidget {
  const _SupplyMenuRow(this.glyph, this.title, this.description, this.onTap);

  final _SupplyGlyph glyph;
  final String title, description;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xffded3b7),
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: _supplyBorder),
      borderRadius: BorderRadius.all(Radius.circular(6)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .58 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xff566348),
                      border: Border.all(color: const Color(0xff899477)),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    alignment: Alignment.center,
                    child: _SupplyIcon(glyph),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _supplyMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _SupplyIcon(_SupplyGlyph.chevron, size: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

enum _SupplyGlyph { plus, history, list, sync, coffee, water, back, chevron }

class _SupplyIcon extends StatelessWidget {
  const _SupplyIcon(this.glyph, {this.size = 24});
  final _SupplyGlyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (path, extra) = switch (glyph) {
      _SupplyGlyph.plus => ('M5 12 H19 M12 5 V19', ''),
      _SupplyGlyph.history => (
        'M3 10 A9 9 0 1 1 4 17 M3 4 V10 H9 M12 7 V12 L16 15',
        '',
      ),
      _SupplyGlyph.list => (
        'M8 6 H21 M8 12 H21 M8 18 H21',
        '<g fill="#E9E1C7" stroke="none"><circle cx="3" cy="6" r=".8"/><circle cx="3" cy="12" r=".8"/><circle cx="3" cy="18" r=".8"/></g>',
      ),
      _SupplyGlyph.sync => (
        'M21 7 H3 L8 2 M3 7 L8 12 M3 17 H21 L16 12 M21 17 L16 22',
        '',
      ),
      _SupplyGlyph.coffee => (
        'M3 9 H17 V17 Q17 21 13 21 H7 Q3 21 3 17 Z M17 10 H19 A3 3 0 0 1 19 16 H17 M6 2 V5 M10 2 V5 M14 2 V5',
        '',
      ),
      _SupplyGlyph.water => (
        'M13 2 C13 6 21 10 21 16 A7 7 0 0 1 8 19 M6 5 C6 8 1 11 1 14 A5 5 0 0 0 11 14 C11 11 6 8 6 5 Z',
        '',
      ),
      _SupplyGlyph.back => ('M13 2 L3 12 L13 22 M3 12 H22', ''),
      _SupplyGlyph.chevron => ('M6 2 L12 8 L6 14', ''),
    };
    final (viewBox, stroke, strokeWidth) = switch (glyph) {
      _SupplyGlyph.water => ('0 0 24 24', '#6C8054', '1.6'),
      _SupplyGlyph.back => ('0 0 24 24', '#E5DEC6', '2'),
      _SupplyGlyph.chevron => ('0 0 16 16', '#766C52', '1.6'),
      _ => ('0 0 24 24', '#E9E1C7', '1.8'),
    };
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox">'
      '<g fill="none" stroke="$stroke" stroke-width="$strokeWidth" '
      'stroke-linecap="round" stroke-linejoin="round"><path d="$path"/>$extra</g></svg>',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}
