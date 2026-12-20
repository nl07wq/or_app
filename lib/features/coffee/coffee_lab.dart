import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/startup_gate.dart';
import 'coffee_art.dart';
import 'coffee_completion.dart';
import 'coffee_controller.dart';
import 'coffee_model.dart';
import 'coffee_stage_art.dart';

const _background = Color(0xff211713);
const _display = Color(0xff130d09);
const _border = Color(0xffa58060);
const _warm = Color(0xffffd49b);
const _text = Color(0xfff2dfc5);
const _secondary = Color(0xffc5a586);
const _beige = Color(0xffdec5a4);
const _lcdInk = Color(0xff503321);
const _ice = Color(0xff9abbc3);

class CoffeeScope extends InheritedWidget {
  const CoffeeScope({
    super.key,
    required this.controller,
    this.onOpen,
    required super.child,
  });
  final CoffeeController? controller;
  final VoidCallback? onOpen;
  static CoffeeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoffeeScope>()?.controller;
  @override
  bool updateShouldNotify(CoffeeScope oldWidget) =>
      oldWidget.controller != controller;
}

Widget? coffeeToolbarTitle(BuildContext context, Widget? title) {
  final scope = context.dependOnInheritedWidgetOfExactType<CoffeeScope>();
  final c = scope?.controller;
  final open = scope?.onOpen;
  if (c == null || open == null) return title;
  return ListenableBuilder(
    listenable: Listenable.merge([c, c.timerRoute]),
    builder: (context, _) {
      if (!c.available ||
          !c.active ||
          c.timerRoute.value ||
          StartupGate.blocksDashboard(context) ||
          MediaQuery.viewInsetsOf(context).bottom > 0) {
        return title ?? const SizedBox.shrink();
      }
      return LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth < 138) return title ?? const SizedBox.shrink();
          final compact = bounds.maxWidth < 260;
          final timerWidth = compact ? 92.0 : 170.0;
          return Row(
            children: [
              Expanded(
                child: ClipRect(
                  key: const ValueKey('coffee-toolbar-title'),
                  child: title is Text && title.data != null
                      ? Text(
                          title.data!,
                          style: title.style,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          semanticsLabel: title.data,
                        )
                      : DefaultTextStyle.merge(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          child: title ?? const SizedBox.shrink(),
                        ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                key: const ValueKey('coffee-toolbar-timer'),
                width: timerWidth,
                child: CoffeeMiniTimer(
                  controller: c,
                  onOpen: open,
                  compact: compact,
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

ThemeData _coffeeTheme() {
  final scheme = const ColorScheme.dark(
    primary: _warm,
    secondary: _secondary,
    surface: _background,
    onSurface: _text,
    onPrimary: _lcdInk,
    outline: _border,
  );
  return ThemeData.dark(useMaterial3: true).copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: _background,
    textTheme: ThemeData.dark().textTheme.apply(
      fontFamily: 'IBMPlexMono',
      fontFamilyFallback: ['MPlus1Code'],
      bodyColor: _text,
      displayColor: _text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _background,
      foregroundColor: _text,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: _display,
      border: OutlineInputBorder(),
      labelStyle: TextStyle(color: _secondary),
    ),
  );
}

Widget _emblem({Color? bag}) => CustomPaint(
  size: Size(bag == null ? 26 : 48, bag == null ? 26 : 64),
  painter: CoffeeArt(bag: bag),
);
Widget _housing(
  Widget child, {
  EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  bool station = false,
}) => Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: station
          ? const [Color(0xff563c2d), Color(0xff493226)]
          : const [Color(0xff694937), Color(0xff2a1d17)],
    ),
    border: Border.all(color: _border),
    borderRadius: BorderRadius.circular(12),
  ),
  padding: padding,
  child: child,
);
Widget _button(
  String text,
  VoidCallback? action, {
  bool selected = true,
  bool station = false,
  bool destructive = false,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: selected
            ? (destructive
                  ? [const Color(0xff854238), const Color(0xff38221e)]
                  : [const Color(0xffa77b53), const Color(0xff6e4931)])
            : [const Color(0xff463125), _display],
      ),
      border: Border.all(
        color: destructive
            ? const Color(0xffa5685d)
            : (station ? const Color(0xffb38c67) : _border),
      ),
      borderRadius: BorderRadius.circular(5),
    ),
    child: TextButton(
      onPressed: action,
      style: TextButton.styleFrom(
        foregroundColor: destructive ? const Color(0xffffe3da) : _text,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      child: destructive
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Symbols.delete_outline, size: 18),
                const SizedBox(width: 6),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            )
          : Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
    ),
  ),
);
Widget _page(
  String title,
  List<Widget> children, {
  bool logo = false,
  Widget? footer,
  bool station = false,
}) => Theme(
  data: station
      ? _coffeeTheme().copyWith(
          scaffoldBackgroundColor: const Color(0xff211813),
        )
      : _coffeeTheme(),
  child: Scaffold(
    appBar: AppBar(
      title: Builder(
        builder: (context) => coffeeToolbarTitle(
          context,
          logo
              ? Row(
                  children: [
                    if (logo) ...[_emblem(), const SizedBox(width: 8)],
                    Expanded(child: Text(title)),
                  ],
                )
              : Text(title),
        )!,
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 530),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
            children: children,
          ),
        ),
      ),
    ),
    bottomNavigationBar: footer == null
        ? null
        : SafeArea(
            top: false,
            minimum: const EdgeInsets.symmetric(horizontal: 10),
            child: footer,
          ),
  ),
);
Widget _stack(List<Widget> children) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
Future<bool> _confirm(
  BuildContext context,
  String title, {
  bool japanese = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: _coffeeTheme(),
        child: AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(japanese ? 'キャンセル' : 'CANCEL'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(japanese ? '確認' : 'CONFIRM'),
            ),
          ],
        ),
      ),
    ) ??
    false;

Widget _field(
  String label,
  String value,
  ValueChanged<String> changed, {
  bool number = false,
  int lines = 1,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: TextFormField(
    initialValue: value,
    onChanged: changed,
    maxLines: lines,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    decoration: InputDecoration(labelText: label),
  ),
);

Widget _choice<T>(
  String label,
  T value,
  Map<T, String> entries,
  ValueChanged<T> change,
) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final e in entries.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value, maxLines: 2)),
    ],
    onChanged: (next) {
      if (next != null) change(next);
    },
  ),
);

Widget _error(CoffeeController c) => c.error == null
    ? const SizedBox.shrink()
    : Text(c.error!, style: const TextStyle(color: Color(0xffffb495)));

int? _openingDays(Object? value, DateTime now) {
  if (value is! String || value.isEmpty) return null;
  try {
    final opened = DateTime.parse(coffeeDate(value));
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(opened.year, opened.month, opened.day)).inDays;
    return days < 0 ? null : days;
  } on FormatException {
    return null;
  }
}

String _beanStock(CoffeeJson? bean) {
  final stock = bean?['stock'] as num?;
  return stock == null
      ? '--'
      : '${stock.toString().replaceFirst(RegExp(r'\.0$'), '')} g';
}

String _stockGrams(num value) =>
    value.toString().replaceFirst(RegExp(r'\.0$'), '');

/// The value entered is stock before this brew, never stock after consumption.
Future<int?> _stockDialog(
  BuildContext context,
  String name,
  num stock, {
  num? minimum,
  Future<bool> Function(int)? update,
}) async {
  var input = _stockGrams(stock);
  String? error;
  var busy = false;
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => Theme(
      data: _coffeeTheme(),
      child: StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('登録残量を修正'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name),
                Text('現在の登録残量 ${_stockGrams(stock)}g'),
                const Text('今回使用する前の実在庫を入力してください。'),
                TextFormField(
                  initialValue: input,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '修正後の実在庫（g）'),
                  onChanged: (v) => input = v,
                ),
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: Color(0xffffb495)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('キャンセル'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final value = int.tryParse(input.trim());
                      if (value == null ||
                          value < 0 ||
                          value > 1000000 ||
                          (minimum != null && value < minimum)) {
                        setState(
                          () => error = minimum == null
                              ? '0以上の整数を入力してください。'
                              : '使用量 ${_stockGrams(minimum)}g 以上を入力してください。',
                        );
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      final ok = update == null || await update(value);
                      if (!context.mounted) return;
                      if (ok) {
                        Navigator.pop(context, value);
                      } else {
                        setState(() {
                          busy = false;
                          error = '残量を更新できませんでした。再度お試しください。';
                        });
                      }
                    },
              child: Text(update == null ? '修正を確定' : '残量を更新'),
            ),
          ],
        ),
      ),
    ),
  );
}

CoffeeRecipe _preferredRecipe(CoffeeController c, CoffeeJson? bean, bool ice) {
  final recipes = c.recipes(ice);
  final id = bean?[ice ? 'iceRecipe' : 'hotRecipe'];
  return recipes.where((recipe) => recipe.id == id).firstOrNull ??
      recipes.first;
}

Widget _stationHeader(String label) => Text(
  label,
  style: const TextStyle(
    color: Color(0xffd4b391),
    fontWeight: FontWeight.bold,
    letterSpacing: 1,
  ),
);

Widget _stationPanel(List<Widget> content) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: _housing(_stack(content), station: true),
);

Widget _stationLcd(
  String heading,
  String value,
  String caption,
) => DecoratedBox(
  decoration: BoxDecoration(
    color: const Color(0xff160f0b),
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: _border),
  ),
  child: Padding(
    padding: const EdgeInsets.all(8),
    child: _stack([
      Text(heading, style: const TextStyle(color: _secondary, fontSize: 11)),
      Text(
        value,
        style: const TextStyle(
          color: _warm,
          fontSize: 24,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      Text(caption, style: const TextStyle(color: _secondary, fontSize: 11)),
    ]),
  ),
);

class CoffeeLabPage extends StatelessWidget {
  const CoffeeLabPage({super.key, required this.controller});
  final CoffeeController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final bean = c.selected;
      final days = _openingDays(
        bean?['opening'],
        DateTime.fromMillisecondsSinceEpoch(c.now),
      );
      final ready = c.data != null;
      final grind = bean?['grind'] as String?;
      return _page(
        'COFFEE LAB',
        [
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: RepaintBoundary(
              child: AspectRatio(
                aspectRatio: 340 / 166,
                child: CustomPaint(painter: HandDripStationArt()),
              ),
            ),
          ),
          _stationPanel([
            _stationHeader('SELECTED BEAN'),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 58,
                  height: 75,
                  child: bean == null
                      ? const Center(
                          child: Opacity(
                            opacity: .45,
                            child: CustomPaint(
                              size: Size(38, 38),
                              painter: CoffeeArt(),
                            ),
                          ),
                        )
                      : RepaintBoundary(
                          child: CustomPaint(
                            painter: CoffeeShelfBagArt(
                              Color(coffeeBagColors[bean['bag'] as int]),
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _stack([
                    Text(
                      bean?['name'] as String? ?? 'NO BEAN SELECTED',
                      style: const TextStyle(
                        fontSize: 21,
                        color: _warm,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (bean case {
                      'roast': final String roast,
                    } when roast.isNotEmpty)
                      Text(roast),
                    if (bean != null)
                      Text(
                        days == null ? '開封日数 —' : '開封から $days 日',
                        style: const TextStyle(color: _secondary),
                      ),
                  ]),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _stationLcd(
                    'GRIND',
                    grind == null || grind.isEmpty ? '--' : grind,
                    '推奨挽き目',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: _stationLcd('STOCK', _beanStock(bean), '在庫量')),
              ],
            ),
            const SizedBox(height: 8),
            const Text('抽出するコーヒー豆を選択します。'),
            _button(
              'SELECT BEAN',
              ready ? () => _open(context, _BeanShelf(c)) : null,
              station: true,
            ),
          ]),
          _stationPanel([
            _stationHeader('BREWING STATION'),
            const SizedBox(height: 8),
            Row(
              children: [
                _StationDial(
                  c,
                  target: _preferredRecipe(c, bean, false).finish,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('抽出タイマー\n抽出条件を設定し、蒸らし・投湯・落ち切りまでガイドします。'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _button(
              c.session == null
                  ? 'BREW TIMER'
                  : c.active
                  ? 'RETURN TO COFFEE TIMER'
                  : 'REVIEW STOPPED BREW',
              ready
                  ? () => _open(
                      context,
                      c.session == null
                          ? _BrewSettings(c)
                          : CoffeeTimerPage(controller: c),
                    )
                  : null,
              station: true,
            ),
          ]),
          _stationLink(
            'BEAN SHELF',
            Symbols.inventory_2,
            '豆の登録・焙煎日・開封日・在庫を管理します。',
            ready ? () => _open(context, _BeanShelf(c)) : null,
          ),
          _stationLink(
            'BREW LOG',
            Symbols.menu_book,
            '過去の抽出条件や味覚評価を確認します。',
            ready ? () => _open(context, _BrewLog(c)) : null,
          ),
          if (c.error != null) _error(c),
          if (!ready && c.error == null) const Text('LOADING COFFEE LAB…'),
          const Text(
            'OPERATION REBOOT / COFFEE LAB',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xff98795e),
              fontSize: 10,
              letterSpacing: 1,
            ),
          ),
        ],
        logo: true,
        station: true,
      );
    },
  );
}

Widget _stationLink(
  String action,
  IconData icon,
  String description,
  VoidCallback? open,
) => _stationPanel([
  Row(
    children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xff2c1e16),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xff8d694b)),
        ),
        child: Icon(icon, color: const Color(0xffd5b18a)),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(description)),
    ],
  ),
  const SizedBox(height: 8),
  _button(action, open, station: true),
]);

class _StationDial extends StatelessWidget {
  const _StationDial(this.c, {required this.target});
  final CoffeeController c;
  final int target;

  @override
  Widget build(BuildContext context) {
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final session = c.session;
    return SizedBox.square(
      dimension: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: CoffeeStationDialArt()),
            ),
          ),
          if (isCurrent && session?.phase == CoffeePhase.running)
            ValueListenableBuilder(
              valueListenable: c.tick,
              builder: (_, _, _) => _readout(session),
            )
          else
            _readout(session),
        ],
      ),
    );
  }

  Widget _readout(CoffeeSession? session) {
    final seconds = session == null ? target : c.elapsed ~/ 1000;
    final state = switch (session?.phase) {
      null => 'TARGET',
      CoffeePhase.running => session!.brew.stage(seconds).name,
      CoffeePhase.paused => 'PAUSED',
      CoffeePhase.stopped => 'STOPPED',
    };
    return Semantics(
      label: '${coffeeTime(seconds)} $state',
      excludeSemantics: true,
      child: SizedBox(
        width: 45,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                coffeeTime(seconds),
                style: const TextStyle(
                  color: _warm,
                  fontSize: 14.4,
                  height: 1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                state,
                style: const TextStyle(
                  color: _secondary,
                  fontSize: 6.4,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BeanShelf extends StatelessWidget {
  const _BeanShelf(this.c);
  final CoffeeController c;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final beans = c.beans;
      final active = beans.where((bean) => bean['archived'] != true).toList();
      final archived = beans.where((bean) => bean['archived'] == true).toList();
      return _page('BEAN SHELF', [
        const Text('コーヒー豆を登録し、焙煎日・開封日・在庫量を管理します。'),
        const SizedBox(height: 8),
        _button(
          'REGISTER BEAN',
          () => _open(context, _BeanEditor(c)),
          station: true,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xff3d2a20),
            border: Border.all(color: const Color(0xff997553)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: _stack([
            Row(
              children: [
                Expanded(child: _stationHeader('ACTIVE BEANS')),
                Text(
                  active.length.toString().padLeft(2, '0'),
                  style: const TextStyle(color: _warm, fontSize: 23),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < math.max(1, (active.length + 2) ~/ 3); i++)
              _shelfRow(context, active.skip(i * 3).take(3).toList()),
            if (active.isEmpty) const Text('コーヒー豆を登録してください。'),
          ]),
        ),
        const SizedBox(height: 12),
        _housing(
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Symbols.inventory_2),
            title: Text('保管済みの豆  ${archived.length}'),
            children: [
              for (final bean in archived)
                ListTile(
                  leading: _emblem(
                    bag: Color(coffeeBagColors[bean['bag'] as int]),
                  ),
                  title: Text(bean['name'] as String),
                  subtitle: Text(_beanStock(bean)),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => _open(context, _BeanEditor(c, bean: bean)),
                ),
            ],
          ),
        ),
        _error(c),
      ], station: true);
    },
  );

  Widget _shelfRow(BuildContext context, List<CoffeeJson> beans) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ColoredBox(
        color: const Color(0xff251a13),
        child: Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 108,
                  child: i >= beans.length
                      ? TextButton(
                          onPressed: () => _open(context, _BeanEditor(c)),
                          child: const CustomPaint(
                            painter: _EmptyShelfSlot(),
                            child: SizedBox(
                              width: 65,
                              height: 82,
                              child: Center(
                                child: Icon(
                                  Symbols.add,
                                  color: Color(0xff977454),
                                  semanticLabel: 'REGISTER BEAN',
                                ),
                              ),
                            ),
                          ),
                        )
                      : _slot(context, beans[i], art: true),
                ),
              ),
            ],
          ],
        ),
      ),
      Container(
        height: 9,
        decoration: const BoxDecoration(
          color: Color(0xff916a48),
          border: Border(top: BorderSide(color: Color(0xffc09b72), width: 2)),
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: i >= beans.length
                  ? const SizedBox()
                  : _slot(context, beans[i], art: false),
            ),
          ],
        ],
      ),
      const SizedBox(height: 8),
    ],
  );

  Widget _slot(BuildContext context, CoffeeJson bean, {required bool art}) =>
      InkWell(
        onTap: () => _open(context, _BeanEditor(c, bean: bean)),
        child: art
            ? Semantics(
                label: bean['name'] as String,
                button: true,
                child: Center(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: const Size(76, 108),
                      painter: CoffeeShelfBagArt(
                        Color(coffeeBagColors[bean['bag'] as int]),
                      ),
                    ),
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  children: [
                    Text(
                      bean['name'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      _beanStock(bean),
                      style: const TextStyle(color: _secondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
      );
}

class _EmptyShelfSlot extends CustomPainter {
  const _EmptyShelfSlot();

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      );
    final paint = Paint()
      ..color = const Color(0xff72533b)
      ..style = PaintingStyle.stroke;
    for (final metric in edge.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 8) {
        canvas.drawPath(
          metric.extractPath(offset, math.min(offset + 4, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_EmptyShelfSlot oldDelegate) => false;
}

class _BeanEditor extends StatefulWidget {
  const _BeanEditor(this.c, {this.bean});
  final CoffeeController c;
  final CoffeeJson? bean;
  @override
  State<_BeanEditor> createState() => _BeanEditorState();
}

class _BeanEditorState extends State<_BeanEditor> {
  late final CoffeeJson draft = {
    ...(widget.bean ?? {'id': coffeeId(), 'bag': 0, 'archived': false}),
  };
  late String stock = widget.bean?['stock']?.toString() ?? '';
  String? error;
  bool saving = false;

  Future<void> save({bool select = false, bool? archived}) async {
    if (saving) return;
    if ((draft['name'] as String? ?? '').trim().isEmpty) {
      setState(() => error = '豆の名称を入力してください。');
      return;
    }
    final amount = double.tryParse(stock.trim());
    if (stock.trim().isNotEmpty &&
        (amount == null ||
            !amount.isFinite ||
            amount < 0 ||
            amount > 1000000)) {
      setState(() => error = '在庫量は0〜1000000 gの範囲で入力してください。');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final updated = {
        ...draft,
        'name': coffeeName(draft['name']),
        'stock': amount,
        'archived': archived ?? draft['archived'],
      };
      final ok = await widget.c.change((state) {
        final beans = coffeeRows(state['beans']);
        final index = beans.indexWhere((row) => row['id'] == updated['id']);
        if (index < 0) {
          beans.add(updated);
        } else {
          beans[index] = {
            ...beans[index],
            ...updated,
            'last': beans[index]['last'],
            'favorite': beans[index]['favorite'],
          };
        }
        state['beans'] = beans;
        if (select) state['selected'] = updated['id'];
        if (updated['archived'] == true && state['selected'] == updated['id']) {
          state['selected'] = null;
        }
      });
      if (!mounted) return;
      if (ok) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(
          const SnackBar(content: Text('コーヒー豆の情報を保存しました。')),
        );
      } else {
        setState(() => error = '保存できませんでした。もう一度お試しください。');
      }
    } catch (_) {
      if (mounted) setState(() => error = '保存できませんでした。もう一度お試しください。');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  static const _roasts = [
    'ライトロースト',
    'シナモンロースト',
    'ミディアムロースト',
    'ハイロースト',
    'シティロースト',
    'フルシティロースト',
    'フレンチロースト',
    'イタリアンロースト',
  ];

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.auto,
    labelStyle: TextStyle(
      fontSize: switch (label) {
        '在庫量（g・任意）' || 'アイス用レシピ' || 'ホット用レシピ' => 11,
        _ => 12,
      },
      color: _secondary,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
  );

  Widget _fieldSlot(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SizedBox(height: 56, child: child),
  );

  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 8),
      Expanded(child: right),
    ],
  );

  Widget _textEntry(
    String label,
    String value,
    ValueChanged<String> onChange, {
    bool number = false,
  }) => _fieldSlot(
    TextFormField(
      initialValue: value,
      enabled: !saving,
      onChanged: onChange,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: _decoration(label),
    ),
  );

  Widget _select<T>(
    String label,
    T? value,
    Map<T, String> entries,
    ValueChanged<T> changed,
  ) => _fieldSlot(
    DropdownButtonFormField<T>(
      initialValue: entries.containsKey(value) ? value : null,
      isExpanded: true,
      icon: const Icon(Symbols.arrow_drop_down, size: 18),
      decoration: _decoration(label),
      selectedItemBuilder: (_) => [
        for (final text in entries.values)
          FittedBox(
            alignment: AlignmentDirectional.centerStart,
            fit: BoxFit.scaleDown,
            child: Text(text, maxLines: 1),
          ),
      ],
      items: [
        for (final entry in entries.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(
              entry.value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: saving
          ? null
          : (next) {
              if (next != null) changed(next);
            },
    ),
  );

  Widget _picker(
    String label,
    String? value,
    IconData icon,
    Future<void> Function(BuildContext) open,
  ) => _fieldSlot(
    Builder(
      builder: (context) {
        final hasValue = value != null && value.isNotEmpty;
        return _BeanPickerField(
          label: label,
          value: hasValue ? value : null,
          icon: icon,
          decoration: _decoration(label).copyWith(enabled: !saving),
          onOpen: saving ? null : () => open(context),
        );
      },
    ),
  );

  Widget _date(String key, String label) {
    final value = draft[key] as String?;
    return _picker(label, value, Symbols.calendar_month, (context) async {
      final result = await _coffeeCalendar(context, label, value);
      if (result != null && mounted) {
        setState(() => draft[key] = result.isEmpty ? null : result);
      }
    });
  }

  Widget _roast() {
    final current = draft['roast'] as String?;
    return _select('焙煎度', current, {
      for (final roast in _roasts) roast: roast,
      if (current != null && current.isNotEmpty && !_roasts.contains(current))
        current: current,
    }, (value) => setState(() => draft['roast'] = value));
  }

  Widget _grind() {
    final current = draft['grind'] as String?;
    final choices = [
      for (var value = 15; value <= 30; value++) value.toString(),
    ];
    if (current != null && current.isNotEmpty && !choices.contains(current)) {
      choices.add(current);
    }
    return _picker('推奨挽き目', current, Symbols.arrow_drop_down, (context) async {
      final box = context.findRenderObject()! as RenderBox;
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
      final selected = await showMenu<String>(
        context: context,
        requestFocus: true,
        semanticLabel: '推奨挽き目',
        position: RelativeRect.fromSize(origin & box.size, overlay.size),
        initialValue: current == null || current.isEmpty ? '23' : current,
        constraints: const BoxConstraints(
          maxHeight: 288,
          minWidth: 112,
          maxWidth: 240,
        ),
        items: [
          for (final choice in choices)
            PopupMenuItem(value: choice, child: Text(choice)),
        ],
      );
      if (selected != null && mounted) {
        setState(() => draft['grind'] = selected);
      }
    });
  }

  Widget _recipe(bool ice) {
    final key = ice ? 'iceRecipe' : 'hotRecipe';
    return _select(
      ice ? 'アイス用レシピ' : 'ホット用レシピ',
      draft[key] as String?,
      {
        '': '未設定',
        for (final r in widget.c.recipes(ice))
          r.id: r.name == CoffeeRecipe.example(ice).name && r.finish == 150
              ? '標準（2:30）'
              : r.name,
      },
      (value) => setState(() => draft[key] = value.isEmpty ? null : value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final archived = draft['archived'] == true;
    return _page(widget.bean == null ? 'コーヒー豆登録' : 'コーヒー豆編集', [
      _housing(
        _stack([
          Align(
            alignment: Alignment.centerLeft,
            child: _emblem(bag: Color(coffeeBagColors[draft['bag'] as int])),
          ),
          const SizedBox(height: 12),
          _textEntry(
            '豆の名称',
            draft['name'] as String? ?? '',
            (v) => draft['name'] = v,
          ),
          _pair(
            _textEntry(
              '産地',
              draft['origin'] as String? ?? '',
              (v) => draft['origin'] = v,
            ),
            _roast(),
          ),
          _textEntry(
            '購入店',
            draft['shop'] as String? ?? '',
            (v) => draft['shop'] = v,
          ),
          _pair(_date('roastDate', '焙煎日'), _date('opening', '開封日')),
          _pair(
            _grind(),
            _textEntry('在庫量（g・任意）', stock, (v) => stock = v, number: true),
          ),
          _select('豆袋の色', draft['bag'] as int, {
            0: '濃い茶色',
            1: '栗色',
            2: 'キャラメル色',
          }, (v) => setState(() => draft['bag'] = v)),
          _pair(_recipe(false), _recipe(true)),
          if (error != null) Semantics(liveRegion: true, child: Text(error!)),
          _button('登録・保存', saving ? null : save),
          _button(
            '保存して選択',
            saving || archived ? null : () => save(select: true),
          ),
          if (widget.bean != null)
            _button(
              archived ? '豆を復元' : '豆を保管',
              saving
                  ? null
                  : () async {
                      if (await _confirm(
                            context,
                            archived ? '豆を復元しますか？' : 'この豆を保管しますか？',
                            japanese: true,
                          ) &&
                          mounted) {
                        await save(archived: !archived);
                      }
                    },
            ),
          if (widget.bean != null) ...[
            const SizedBox(height: 8),
            _button(
              '豆を削除',
              saving
                  ? null
                  : () async {
                      final name = (draft['name'] as String? ?? '').trim();
                      final confirmed = await _coffeeDeleteConfirm(
                        context,
                        name,
                      );
                      if (!confirmed || !mounted) return;
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      final ok = await widget.c.deleteBean(
                        draft['id'] as String,
                      );
                      if (!context.mounted) return;
                      if (ok) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('コーヒー豆を削除しました。抽出履歴は保持されています。'),
                          ),
                        );
                      } else {
                        setState(
                          () => error =
                              widget.c.error ?? '削除できませんでした。もう一度お試しください。',
                        );
                      }
                      if (mounted) setState(() => saving = false);
                    },
              destructive: true,
            ),
          ],
        ]),
      ),
    ]);
  }
}

Future<bool> _coffeeDeleteConfirm(BuildContext context, String name) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xff2a1b15),
      title: const Text(
        'コーヒー豆を削除しますか？',
        style: TextStyle(color: Color(0xfff1dcc3)),
      ),
      content: Text(
        '「$name」\n登録された豆の情報を削除します。過去の抽出記録は保持されます。この操作は取り消せません。',
        style: const TextStyle(color: Color(0xffd4b391)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xff854238),
            foregroundColor: const Color(0xffffe3da),
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('削除する'),
        ),
      ],
    ),
  );
  return result == true;
}

class _BeanPickerField extends StatefulWidget {
  const _BeanPickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.decoration,
    required this.onOpen,
  });

  final String label;
  final String? value;
  final IconData icon;
  final InputDecoration decoration;
  final Future<void> Function()? onOpen;

  @override
  State<_BeanPickerField> createState() => _BeanPickerFieldState();
}

class _BeanPickerFieldState extends State<_BeanPickerField> {
  bool focused = false;
  bool opened = false;

  Future<void> _open() async {
    if (opened || widget.onOpen == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => opened = true);
    try {
      await widget.onOpen!();
    } finally {
      if (mounted) setState(() => opened = false);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    value: widget.value,
    button: true,
    enabled: widget.onOpen != null,
    onTap: widget.onOpen == null ? null : _open,
    excludeSemantics: true,
    child: InkWell(
      onTap: widget.onOpen == null ? null : _open,
      onFocusChange: (value) => setState(() => focused = value),
      child: InputDecorator(
        decoration: widget.decoration,
        isEmpty: widget.value == null,
        isFocused: focused || opened,
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                alignment: AlignmentDirectional.centerStart,
                fit: BoxFit.scaleDown,
                child: Text(widget.value ?? '', maxLines: 1),
              ),
            ),
            Icon(widget.icon, size: 20, color: _secondary),
          ],
        ),
      ),
    ),
  );
}

Future<String?> _coffeeCalendar(
  BuildContext context,
  String label,
  String? raw,
) {
  final original = DateTime.tryParse(raw ?? '');
  var selected = original;
  return showDialog<String>(
    context: context,
    builder: (context) => Theme(
      data: _coffeeTheme(),
      child: Localizations.override(
        context: context,
        delegates: const [_CoffeeCalendarDelegate()],
        child: StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            backgroundColor: _background,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            title: Text(label),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            content: SizedBox(
              width: 322,
              child: SingleChildScrollView(
                child: CalendarDatePicker(
                  initialDate: original,
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999, 12, 31),
                  onDateChanged: (value) => setState(() => selected = value),
                ),
              ),
            ),
            actions: [
              TextButton(
                style: _coffeeCalendarAction,
                onPressed: raw == null || raw.isEmpty
                    ? null
                    : () => Navigator.pop(context, ''),
                child: const Text('クリア'),
              ),
              TextButton(
                style: _coffeeCalendarAction,
                onPressed: () => Navigator.pop(context),
                child: const Text('キャンセル'),
              ),
              TextButton(
                style: _coffeeCalendarAction,
                onPressed: selected == null
                    ? null
                    : () {
                        final date = selected!;
                        Navigator.pop(
                          context,
                          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                        );
                      },
                child: const Text('決定'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

final _coffeeCalendarAction = TextButton.styleFrom(
  minimumSize: const Size(44, 44),
  padding: const EdgeInsets.symmetric(horizontal: 8),
);

class _CoffeeCalendarDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _CoffeeCalendarDelegate();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const _CoffeeCalendarLabels());
  @override
  bool shouldReload(_CoffeeCalendarDelegate old) => false;
}

class _CoffeeCalendarLabels extends DefaultMaterialLocalizations {
  const _CoffeeCalendarLabels();
  @override
  List<String> get narrowWeekdays => const ['日', '月', '火', '水', '木', '金', '土'];
  @override
  String formatMonthYear(DateTime date) => '${date.year}年${date.month}月';
  @override
  String formatFullDate(DateTime date) =>
      '${formatMonthYear(date)}${date.day}日（${narrowWeekdays[date.weekday % 7]}）';
  @override
  String get nextMonthTooltip => '翌月';
  @override
  String get previousMonthTooltip => '前月';
  @override
  String get selectYearSemanticsLabel => '年を選択';
}

Widget _coffeePair(Widget first, Widget second) => LayoutBuilder(
  builder: (context, constraints) => constraints.maxWidth < 240
      ? Column(children: [first, second])
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 8),
            Expanded(child: second),
          ],
        ),
);

Widget _coffeeAction(
  String label,
  IconData icon,
  VoidCallback? action, {
  bool primary = false,
  bool destructive = false,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(44, 48),
      foregroundColor: destructive ? const Color(0xffc98a79) : _text,
      backgroundColor: primary
          ? const Color(0xff956d4b)
          : const Color(0xff503727),
      side: const BorderSide(color: _border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    onPressed: action,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (label.contains('\n'))
          Icon(icon, size: 22, color: const Color(0xff9abbc3))
        else
          Icon(icon, size: 20),
        const SizedBox(width: 6),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  ),
);

class _BrewSettings extends StatefulWidget {
  const _BrewSettings(this.c, {this.previous});
  final CoffeeController c;
  final CoffeeBrew? previous;
  @override
  State<_BrewSettings> createState() => _BrewSettingsState();
}

class _BrewSettingsState extends State<_BrewSettings> {
  late CoffeeJson? bean = widget.previous == null
      ? widget.c.selected
      : widget.c.beans
            .where((b) => b['id'] == widget.previous!.bean['id'])
            .firstOrNull;
  late bool ice = widget.previous?.recipe.ice ?? false;
  late String strength = widget.previous?.strength ?? 'NORMAL';
  late CoffeeRecipe recipe = widget.previous?.recipe ?? _preferred();
  late String grams = widget.previous?.grams.toString() ?? '20';
  late String ratio = widget.previous?.ratio.toString() ?? _preset();
  late String grind =
      widget.previous?.grind ?? (bean?['grind'] as String? ?? '');
  late String temperature =
      widget.previous?.temperature.toString() ?? recipe.temperature.toString();
  late String fraction =
      widget.previous?.fraction.toString() ??
      (widget.c.settings['iceFraction'] ?? recipe.fraction).toString();
  String newName = '';
  int revision = 0;
  String? error;
  final _newId = coffeeId();

  CoffeeRecipe _preferred() => _preferredRecipe(widget.c, bean, ice);

  String _preset() =>
      (widget.c.settings['ratio-$ice-$strength'] ??
              switch (strength) {
                'LIGHT' => 17,
                'STRONG' => 13,
                _ => 15,
              })
          .toString();
  void _update(void Function() change) => setState(change);
  CoffeeJson? get currentBean =>
      widget.c.beans.where((b) => b['id'] == bean?['id']).firstOrNull;

  Future<void> _correctStock() async {
    final selected = currentBean;
    final stock = selected?['stock'] as num?;
    if (selected == null || stock == null) return;
    await _stockDialog(
      context,
      selected['name'] as String,
      stock,
      update: (value) => widget.c.correctStock(
        selected['id'] as String,
        value,
        expectedStock: stock,
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _stockStatus() => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final stock = currentBean?['stock'] as num?;
      final parsedDose = double.tryParse(grams);
      final dose = parsedDose != null && parsedDose.isFinite
          ? parsedDose
          : null;
      final short =
          stock != null && dose != null && dose.round() > stock.round();
      if (!short) return const SizedBox.shrink();
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '登録残量 ${stock.round()}g / 設定量 ${dose.round()}g',
                  style: TextStyle(
                    fontSize: 12,
                    color: short ? const Color(0xffffb495) : _secondary,
                  ),
                ),
                if (short)
                  Text(
                    '不足${dose.round() - stock.round()}g · 在庫を確認してください',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xffffb495),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _button('残量修正', _correctStock),
        ],
      );
    },
  );
  void _select(CoffeeRecipe next) {
    recipe = next;
    ratio = next.ratio.toString();
    temperature = next.temperature.toString();
    grind = next.grind.isEmpty
        ? (bean?['grind']?.toString() ?? '')
        : next.grind;
    fraction = (widget.c.settings['iceFraction'] ?? next.fraction).toString();
    revision++;
  }

  CoffeeBrew _draft({bool requireName = true}) => CoffeeBrew.read({
    'bean':
        bean ??
        {
          'id': _newId,
          'name': requireName ? newName : 'NEW BEAN',
          'bag': 0,
          'archived': false,
        },
    'recipe': recipe.json,
    'strength': strength,
    'grams': double.tryParse(grams),
    'ratio': double.tryParse(ratio),
    'temperature': double.tryParse(temperature),
    'grind': grind,
    'fraction': ice ? double.tryParse(fraction) : 0.0,
  });
  void _reuse(String key) {
    if (bean?[key] == null) return;
    final brew = CoffeeBrew.read({...coffeeMap(bean![key]), 'bean': bean});
    _update(() {
      ice = brew.recipe.ice;
      strength = brew.strength;
      recipe = brew.recipe;
      grams = brew.grams.toString();
      ratio = brew.ratio.toString();
      temperature = brew.temperature.toString();
      grind = brew.grind;
      fraction = brew.fraction.toString();
      revision++;
    });
  }

  Widget _doseField() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: TextFormField(
      key: ValueKey('dose-$revision'),
      initialValue: grams,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (value) => _update(() => grams = value),
      decoration: InputDecoration(
        labelText: '豆量（g）',
        suffixIcon: SizedBox(
          width: 44,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => _adjustDose(1),
                child: const SizedBox(
                  height: 24,
                  width: 44,
                  child: Icon(Symbols.keyboard_arrow_up, size: 20),
                ),
              ),
              InkWell(
                onTap: () => _adjustDose(-1),
                child: const SizedBox(
                  height: 24,
                  width: 44,
                  child: Icon(Symbols.keyboard_arrow_down, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void _adjustDose(int delta) => _update(() {
    final current = double.tryParse(grams);
    grams = _stockGrams(
      math.max(
        .1,
        (current != null && current.isFinite ? current : 20) + delta,
      ),
    );
    revision++;
  });

  Future<void> _customGrind() async {
    var value = grind;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => Theme(
        data: _coffeeTheme(),
        child: AlertDialog(
          title: const Text('挽き目を入力'),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            onChanged: (v) => value = v,
            decoration: const InputDecoration(labelText: '挽き目'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, value.trim()),
              child: const Text('決定'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    _update(() {
      if (selected != null) grind = selected;
      revision++;
    });
  }

  Widget _grindChoice() => _choice(
    '挽き目',
    grind,
    {
      '': '未設定',
      for (var i = 15; i <= 30; i++) i.toString(): i.toString(),
      if (grind.isNotEmpty &&
          ![for (var i = 15; i <= 30; i++) i.toString()].contains(grind))
        grind: grind,
      '__custom__': 'その他を入力',
    },
    (v) {
      if (v == '__custom__') {
        _customGrind();
      } else {
        _update(() => grind = v);
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    CoffeeBrew? calc;
    try {
      calc = _draft(requireName: false);
    } catch (_) {}
    final menu = {for (final r in c.recipes(ice)) r.id: r};
    menu.putIfAbsent(recipe.id, () => recipe);
    if (recipe.id == menu[recipe.id]?.id &&
        !identical(menu[recipe.id], recipe) &&
        widget.previous != null) {
      menu[recipe.id] = recipe;
    }
    return _page('BREW SETTINGS', [
      _housing(
        _stack([
          _choice(
            'コーヒー豆',
            bean?['id'] as String? ?? '',
            {
              '': '新しい豆',
              for (final value in c.beans.where(
                (v) => v['archived'] != true || v['id'] == bean?['id'],
              ))
                value['id'] as String: value['name'] as String,
            },
            (v) => _update(() {
              bean = c.beans.where((b) => b['id'] == v).firstOrNull;
              _select(_preferred());
              ratio = _preset();
            }),
          ),
          if (bean == null) _field('新しい豆の名前', newName, (v) => newName = v),
          if (bean != null)
            Wrap(
              spacing: 8,
              children: [
                if (bean?['last'] != null)
                  _button('前回設定', () => _reuse('last')),
                if (bean?['favorite'] != null)
                  _button('お気に入り設定', () => _reuse('favorite')),
              ],
            ),
          Row(
            children: [
              for (final cold in [false, true])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _button(
                      cold ? 'ICE' : 'HOT',
                      () => _update(() {
                        ice = cold;
                        _select(_preferred());
                        ratio = _preset();
                      }),
                      selected: ice == cold,
                    ),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              for (final value in coffeeStrengths)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _button(
                      value,
                      () => _update(() {
                        strength = value;
                        ratio = _preset();
                        revision++;
                      }),
                      selected: strength == value,
                    ),
                  ),
                ),
            ],
          ),
          KeyedSubtree(
            key: ValueKey(revision),
            child: _stack([
              _coffeePair(
                _doseField(),
                _field(
                  '抽出比率（1:x）',
                  ratio,
                  (v) => _update(() => ratio = v),
                  number: true,
                ),
              ),
              _stockStatus(),
              _coffeePair(
                _grindChoice(),
                _field(
                  '湯温（°C）',
                  temperature,
                  (v) => _update(() => temperature = v),
                  number: true,
                ),
              ),
              _button('${ice ? 'ICE' : 'HOT'} $strength 比率を保存', () async {
                try {
                  final value = coffeeNumber(double.tryParse(ratio), min: .001);
                  await c.change(
                    (data) => data['settings'] = {
                      ...coffeeMap(data['settings']),
                      'ratio-$ice-$strength': value,
                    },
                  );
                  if (mounted) _update(() => error = c.error);
                } catch (e) {
                  _update(() => error = e.toString());
                }
              }),
              if (ice)
                _field(
                  '氷の割合（0–1）',
                  fraction,
                  (v) => _update(() => fraction = v),
                  number: true,
                ),
              _choice('レシピ', recipe.id, {
                for (final r in menu.values) r.id: r.name,
              }, (id) => _update(() => _select(menu[id]!))),
            ]),
          ),
          Row(
            children: [
              Expanded(
                child: _button('レシピ編集', () async {
                  final result = await _open<CoffeeRecipe>(
                    context,
                    _RecipeEditor(c, recipe),
                  );
                  if (mounted && result != null) _update(() => _select(result));
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _button('レシピ新規作成', () async {
                  final initial = CoffeeRecipe.read({
                    ...CoffeeRecipe.example(ice).json,
                    'id': coffeeId(),
                    'name': 'NEW RECIPE',
                  });
                  final result = await _open<CoffeeRecipe>(
                    context,
                    _RecipeEditor(c, initial),
                  );
                  if (mounted && result != null) _update(() => _select(result));
                }),
              ),
            ],
          ),
          if (calc != null) ...[
            LayoutBuilder(
              builder: (context, constraints) => Row(
                children: [
                  Expanded(child: _lcd('総使用水量', '${calc!.total} g')),
                  const SizedBox(width: 4),
                  Expanded(child: _lcd('湯量', '${calc.hot} g')),
                  const SizedBox(width: 4),
                  Expanded(child: _lcd('氷量', '${calc.ice} g')),
                ],
              ),
            ),
          ],
          if (ice) const Text('氷をサーバーに入れてから、スケールをゼロにしてください。'),
          _button('アラーム・画面設定', () => _open(context, _CoffeeOptions(c))),
          _button('抽出タイマーを開く', () async {
            try {
              final value = _draft();
              final stock = currentBean?['stock'] as num?;
              if (stock != null && stock < value.grams) {
                await _correctStock();
                return;
              }
              if (ice) {
                final saved = await c.change(
                  (data) => data['settings'] = {
                    ...coffeeMap(data['settings']),
                    'iceFraction': value.fraction,
                  },
                );
                if (!saved) {
                  if (mounted) _update(() => error = c.error);
                  return;
                }
              }
              if (context.mounted) {
                _open(context, CoffeeTimerPage(controller: c, pending: value));
              }
            } catch (e) {
              _update(() => error = e.toString());
            }
          }),
          if (error != null) Text(error!),
        ]),
      ),
    ]);
  }
}

class _RecipeEditor extends StatefulWidget {
  const _RecipeEditor(this.c, this.recipe);
  final CoffeeController c;
  final CoffeeRecipe recipe;
  @override
  State<_RecipeEditor> createState() => _RecipeEditorState();
}

class _RecipeEditorState extends State<_RecipeEditor> {
  late final CoffeeJson draft = {...widget.recipe.json};
  late final List<CoffeeJson> stages = coffeeRows(draft['stages']);
  String? error;
  final expanded = Set<CoffeeJson>.identity();

  String _time(int? seconds) => coffeeTime(seconds ?? 0);

  int? _seconds(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final minutes = int.tryParse(parts[0]), seconds = int.tryParse(parts[1]);
    if (minutes == null ||
        seconds == null ||
        minutes < 0 ||
        seconds < 0 ||
        seconds > 59) {
      return null;
    }
    return minutes * 60 + seconds;
  }

  @override
  Widget build(BuildContext context) => _page('BREW RECIPE EDITOR', [
    _housing(
      _stack([
        _field('レシピ名', draft['name'].toString(), (v) => draft['name'] = v),
        _field(
          '推奨抽出比率',
          draft['ratio'].toString(),
          (v) => draft['ratio'] = double.tryParse(v),
          number: true,
        ),
        _field(
          '推奨湯温（°C）',
          draft['temperature'].toString(),
          (v) => draft['temperature'] = double.tryParse(v),
          number: true,
        ),
        _field('推奨挽き目', draft['grind'].toString(), (v) => draft['grind'] = v),
        if (widget.recipe.ice)
          _field(
            '氷の割合',
            draft['fraction'].toString(),
            (v) => draft['fraction'] = double.tryParse(v),
            number: true,
          ),
      ]),
    ),
    for (final (i, stage) in stages.indexed)
      Padding(
        key: ObjectKey(stage),
        padding: const EdgeInsets.only(top: 8),
        child: _housing(
          ExpansionTile(
            initiallyExpanded: expanded.contains(stage),
            onExpansionChanged: (v) => setState(() {
              if (v) {
                expanded.add(stage);
              } else {
                expanded.remove(stage);
              }
            }),
            title: Text('工程 ${i + 1} · ${stage['name']}'),
            subtitle: Text(
              '${_time(stage['start'] as int?)} – ${_time(stage['end'] as int?)}',
            ),
            children: [
              _stack([
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '投湯工程 ${i + 1}',
                        style: const TextStyle(color: _warm),
                      ),
                    ),
                    IconButton(
                      tooltip: '工程を上へ移動',
                      onPressed: i == 0
                          ? null
                          : () => setState(
                              () => stages.insert(i - 1, stages.removeAt(i)),
                            ),
                      icon: const Icon(Symbols.arrow_upward),
                    ),
                    IconButton(
                      tooltip: '工程を下へ移動',
                      onPressed: i == stages.length - 1
                          ? null
                          : () => setState(
                              () => stages.insert(i + 1, stages.removeAt(i)),
                            ),
                      icon: const Icon(Symbols.arrow_downward),
                    ),
                    IconButton(
                      tooltip: '工程を削除',
                      onPressed: () => setState(() => stages.removeAt(i)),
                      icon: const Icon(Symbols.delete_outline),
                    ),
                  ],
                ),
                _field(
                  '工程名',
                  stage['name'].toString(),
                  (v) => stage['name'] = v,
                ),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        '開始 mm:ss',
                        _time(stage['start'] as int?),
                        (v) => stage['start'] = _seconds(v),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _field(
                        '終了 mm:ss',
                        _time(stage['end'] as int?),
                        (v) => stage['end'] = _seconds(v),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _field(
                        '投湯割合 %',
                        stage['percent'].toString(),
                        (v) => stage['percent'] = double.tryParse(v),
                        number: true,
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('工程アラーム'),
                  value: stage['alarm'] as bool,
                  onChanged: (v) => setState(() => stage['alarm'] = v),
                ),
              ]),
            ],
          ),
        ),
      ),
    _button(
      '投湯工程を追加',
      () => setState(() {
        final start = stages.isEmpty ? 0 : (stages.last['end'] as int? ?? 0);
        stages.add(CoffeeStage('NEW POUR', start, start + 30, 10).json);
      }),
    ),
    _housing(
      _stack([
        _field(
          '落ち切り開始 mm:ss',
          _time(draft['draw'] as int?),
          (v) => draft['draw'] = _seconds(v),
        ),
        _field(
          '抽出終了 mm:ss',
          _time(draft['finish'] as int?),
          (v) => draft['finish'] = _seconds(v),
        ),
        for (final entry in const {
          'drawAlarm': '落ち切り開始アラーム',
          'finishAlarm': '抽出終了アラーム',
        }.entries)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.value),
            value: draft[entry.key] as bool,
            onChanged: (v) => setState(() => draft[entry.key] = v),
          ),
      ]),
    ),
    _button('レシピを保存', () async {
      try {
        final recipe = CoffeeRecipe.read({...draft, 'stages': stages});
        final saved = await widget.c.change((state) {
          state['recipes'] = [
            ...coffeeRows(state['recipes']).where((r) => r['id'] != recipe.id),
            recipe.json,
          ];
        });
        if (!context.mounted) return;
        if (saved) {
          Navigator.pop(context, recipe);
        } else {
          setState(() => error = widget.c.error);
        }
      } catch (e) {
        if (mounted) setState(() => error = e.toString());
      }
    }),
    if (error != null) Text(error!),
  ]);
}

class _CoffeeOptions extends StatelessWidget {
  const _CoffeeOptions(this.c);
  final CoffeeController c;
  void _set(String k, Object v) => c.change(
    (state) => state['settings'] = {...coffeeMap(state['settings']), k: v},
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => _page('ALARM & SCREEN', [
      _housing(
        _stack([
          SwitchListTile(
            title: const Text('ALARM'),
            value: c.settings['alarm'] != false,
            onChanged: (v) => _set('alarm', v),
          ),
          SwitchListTile(
            title: const Text('KEEP SCREEN ON'),
            value: c.settings['wake'] != false,
            onChanged: (v) => _set('wake', v),
          ),
          _choice(
            'ADVANCE WARNING',
            (c.settings['warning'] ?? 3) as int,
            {0: 'OFF', 3: '3 seconds', 5: '5 seconds', 10: '10 seconds'},
            (v) => _set('warning', v),
          ),
          _Gain(c),
          _button('TEST ALARM', c.active ? null : c.testSound),
          _button(
            'カウントダウン試聴',
            c.active ? null : () => c.testSound(countdown: true),
          ),
          if (c.active && c.soundUnavailable)
            _button(
              'アラーム音を再有効化 / SOUND ON',
              () => c.reactivateSound(gesture: true),
            ),
          if (c.soundUnavailable) const Text('アラーム音を利用できません。'),
          const Text('バックグラウンド中はアラームが鳴らない場合があります。'),
          _error(c),
        ]),
      ),
    ]),
  );
}

class _Gain extends StatefulWidget {
  const _Gain(this.c);
  final CoffeeController c;
  @override
  State<_Gain> createState() => _GainState();
}

class _GainState extends State<_Gain> {
  late double value = (widget.c.settings['gain'] as num?)?.toDouble() ?? .7;
  @override
  Widget build(BuildContext context) => _stack([
    Text('APPLICATION VOLUME ${(100 * value).round()}%'),
    Slider(
      value: value,
      onChanged: (v) => setState(() => value = v),
      onChangeEnd: (v) => widget.c.change(
        (data) =>
            data['settings'] = {...coffeeMap(data['settings']), 'gain': v},
      ),
    ),
  ]);
}

class CoffeeTimerPage extends StatefulWidget {
  const CoffeeTimerPage({super.key, required this.controller, this.pending});
  final CoffeeController controller;
  final CoffeeBrew? pending;
  @override
  State<CoffeeTimerPage> createState() => _CoffeeTimerPageState();
}

class _CoffeeTimerPageState extends State<CoffeeTimerPage> {
  Future<void> _start(CoffeeBrew brew) async {
    final c = widget.controller;
    if (await c.start(brew) || !mounted || c.stockConflict == null) return;
    final bean = c.beans.where((b) => b['id'] == brew.bean['id']).firstOrNull;
    final stock = c.stockConflict!.stock;
    if (bean == null) return;
    await _stockDialog(
      context,
      bean['name'] as String,
      stock,
      update: (value) =>
          c.correctStock(bean['id'] as String, value, expectedStock: stock),
    );
  }

  String? _reviewSession;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.setTimerRoute(true);
    });
  }

  @override
  void dispose() {
    final controller = widget.controller;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => controller.setTimerRoute(false),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final session = c.session;
      final brew = session?.brew ?? widget.pending;
      if (session?.phase == CoffeePhase.stopped) {
        if (session!.events.contains('${session.id}/completed') &&
            _reviewSession != session.id) {
          return _page('COFFEE TIMER', [
            CoffeeCompletion(
              key: ValueKey(session.id),
              seconds: session.elapsed(0) ~/ 1000,
              onReview: () => setState(() => _reviewSession = session.id),
            ),
          ], logo: true);
        }
        return _Review(c, session);
      }
      if (brew == null) {
        return _page('COFFEE TIMER', [
          const Text('No active brewing session.'),
        ], logo: true);
      }
      return _page('COFFEE TIMER', [
        Text(
          brew.bean['name'] as String,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          '${brew.recipe.ice ? 'ICE' : 'HOT'} · ${brew.strength}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _secondary, fontSize: 11),
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder(
          valueListenable: c.tick,
          builder: (context, elapsed, _) => CoffeeStageArt(
            brew: brew,
            elapsedMs: session == null ? 0 : c.elapsed,
            paused: session?.phase == CoffeePhase.paused,
            active: session?.phase == CoffeePhase.running,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
          ),
        ),
        const SizedBox(height: 6),
        ValueListenableBuilder(
          valueListenable: c.tick,
          builder: (context, elapsed, _) {
            final ms = session == null ? 0 : c.elapsed;
            final stage = brew.stage(ms ~/ 1000);
            final count = brew.recipe.stages.length + 1;
            return Row(
              key: const ValueKey('coffee-stage-progress'),
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: i + 1 < stage.index
                            ? const Color(0xffa58060)
                            : i + 1 == stage.index
                            ? _warm
                            : const Color(0xff503727),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: c.tick,
          builder: (context, elapsed, _) {
            final ms = session == null ? 0 : c.elapsed;
            final stage = brew.stage(ms ~/ 1000);
            final instruction = stage.add > 0
                ? (stage.index == 1
                      ? (ms - stage.start * 1000 < 10000 ? '蒸らし・投湯' : '蒸らし・待機')
                      : '${stage.add}gのお湯を注ぐ')
                : (ms ~/ 1000 >= brew.recipe.draw ? '抽出が終わるまで待つ' : '次の投湯まで待つ');
            return Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xff493326),
                border: Border.all(color: _border),
                borderRadius: BorderRadius.circular(8),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final artWidth = (constraints.maxWidth * .29).clamp(
                    70.0,
                    110.0,
                  );
                  return Row(
                    children: [
                      SizedBox(
                        width: artWidth,
                        child: CoffeeStageArt(
                          brew: brew,
                          elapsedMs: ms,
                          equipmentOnly: true,
                          paused: session?.phase == CoffeePhase.paused,
                          active: session?.phase == CoffeePhase.running,
                          reducedMotion: MediaQuery.disableAnimationsOf(
                            context,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              instruction,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _warm,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: _timerMetric(
                                    '今回の投湯量',
                                    '${stage.add} g',
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: _timerMetric(
                                    '累計投湯量',
                                    '${stage.scale} g',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
          decoration: BoxDecoration(
            color: const Color(0xff35251c),
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(child: _timerInfo('豆量', '${brew.grams} g')),
              Expanded(child: _timerInfo('抽出比率', '1:${brew.ratio}')),
              Expanded(child: _timerInfo('総使用水量', '${brew.total} g')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (session == null)
          _button('抽出開始', c.busy ? null : () => _start(brew))
        else
          Row(
            children: [
              Expanded(
                child: _button(
                  session.phase == CoffeePhase.paused ? '再開' : '一時停止',
                  c.busy
                      ? null
                      : session.phase == CoffeePhase.paused
                      ? c.resume
                      : c.pause,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _button('抽出終了', c.busy ? null : c.stop)),
            ],
          ),
        if (brew.recipe.ice)
          Text(
            'ICE ${brew.ice} g · 氷をサーバーに入れてからスケールをゼロにしてください。',
            style: const TextStyle(color: _ice),
          ),
        if (session?.clockWarning == true)
          const Text(
            '端末時刻が変更されたため、経過時間が不正確な可能性があります。',
            style: TextStyle(color: Color(0xffffb495)),
          ),
        if (session?.phase == CoffeePhase.paused)
          const Text('一時停止中', style: TextStyle(color: _warm)),
        if (c.soundUnavailable && c.settings['alarm'] != false) ...[
          const Text('バックグラウンド中はアラームが鳴らない場合があります。'),
          _button(
            'アラーム音を再有効化 / SOUND ON',
            () => c.reactivateSound(gesture: true),
          ),
        ],
        _error(c),
      ], logo: true);
    },
  );
}

Widget _timerMetric(String label, String value) => Container(
  constraints: const BoxConstraints(minHeight: 66),
  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
  decoration: BoxDecoration(
    color: _beige,
    borderRadius: BorderRadius.circular(4),
  ),
  child: Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 10, color: _lcdInk),
      ),
      Text(
        value,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 22,
          color: _lcdInk,
          fontWeight: FontWeight.bold,
        ),
      ),
    ],
  ),
);

Widget _timerInfo(String label, String value) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 10, color: _secondary),
    ),
    Text(
      value,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 14,
        color: _text,
        fontWeight: FontWeight.bold,
      ),
    ),
  ],
);
Widget _lcd(String label, String value) => Container(
  padding: const EdgeInsets.all(6),
  decoration: BoxDecoration(
    color: _beige,
    borderRadius: BorderRadius.circular(4),
  ),
  child: Column(
    children: [
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 10, color: _lcdInk),
      ),
      Text(
        value,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'IBMPlexMono',
          fontFamilyFallback: ['MPlus1Code'],
          fontWeight: FontWeight.w700,
          color: _lcdInk,
          fontSize: 17,
        ),
      ),
    ],
  ),
);

class CoffeeMiniTimer extends StatelessWidget {
  const CoffeeMiniTimer({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.compact,
  });
  final CoffeeController controller;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.tick,
    builder: (context, _, _) {
      final session = controller.session;
      if (session == null || !controller.active) return const SizedBox.shrink();
      final seconds = controller.elapsed ~/ 1000;
      final elapsed = coffeeTime(seconds);
      final stage = session.brew.stage(seconds);
      return Semantics(
        button: true,
        label:
            'Return to active Coffee Timer. $elapsed. ${stage.name}. ${stage.scale} g.',
        excludeSemantics: true,
        onTap: onOpen,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onOpen,
            child: _housing(
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    _emblem(),
                    const SizedBox(width: 4),
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: DefaultTextStyle(
                          style: const TextStyle(
                            fontFamily: 'IBMPlexMono',
                            fontFamilyFallback: ['MPlus1Code'],
                            color: _text,
                            fontSize: 11,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                compact ? elapsed : 'COFFEE TIMER  $elapsed',
                                style: const TextStyle(color: _warm),
                              ),
                              if (!compact)
                                Text('${stage.name} · ${stage.scale} g'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5),
            ),
          ),
        ),
      );
    },
  );
}

Widget _reviewWaterTotal(CoffeeJson review, Map<String, String> raw, bool ice) {
  double? amount(String key) => raw.containsKey(key)
      ? double.tryParse(raw[key]!)
      : (review[key] as num?)?.toDouble();
  final water = amount('water');
  final frozen =
      amount('ice') ??
      (ice || (raw['ice']?.trim().isNotEmpty ?? false) ? null : 0.0);
  final total = water == null || frozen == null ? null : water + frozen;
  return _lcd(
    '総使用水量',
    total == null
        ? '—'
        : '${total.toStringAsFixed(total.truncateToDouble() == total ? 0 : 1)} g',
  );
}

class _Review extends StatefulWidget {
  const _Review(this.c, this.session, {this.record});
  final CoffeeController c;
  final CoffeeSession session;
  final CoffeeJson? record;
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  late final CoffeeJson review = widget.record == null
      ? widget.c.reviewDraft(widget.session)
      : {...coffeeMap(widget.record?['review'] ?? {})};
  bool get prefilled =>
      review['tasteOrigins'] is Map &&
      coffeeMap(
        review['tasteOrigins'],
      ).values.any((v) => v is Map && v['type'] == 'previousRecord');
  void _persist() {
    if (widget.record == null) {
      widget.c.updateReviewDraft(widget.session, review);
    }
  }

  void _rate(String metric, int? value) {
    setState(() {
      review[metric] = value;
      final origins = <String, Object?>{
        if (review['tasteOrigins'] is Map) ...coffeeMap(review['tasteOrigins']),
      };
      if (value == null) {
        origins.remove(metric);
      } else {
        origins[metric] = {'type': 'manual'};
      }
      review['tasteOrigins'] = origins;
    });
    _persist();
  }

  late final double? initialUsage = widget.record == null
      ? widget.session.brew.grams
      : null;
  late final raw = <String, String>{
    if (review['_raw'] is Map)
      for (final entry in coffeeMap(review['_raw']).entries)
        entry.key: entry.value as String,
  };
  bool saving = false;
  String? error;
  @override
  Widget build(BuildContext context) {
    final c = widget.c, s = widget.session;
    return _page(
      widget.record == null ? 'BREW REVIEW' : '抽出記録編集',
      [
        if (prefilled && coffeeTaste.any((key) => review[key] != null))
          const Text('前回評価を反映', style: TextStyle(color: _secondary)),
        _housing(_reviewDetails(s)),
        _housing(
          _stack([
            const Text(
              '抽出実測値',
              style: TextStyle(color: _warm, fontWeight: FontWeight.bold),
            ),
            for (final entry in const {
              'water': '実際の湯量（g）',
              'ice': '実際の氷量（g）',
              'yield': '出来上がり重量（任意測定・g）',
              'usage': '使用した豆の量（g）',
            }.entries)
              if (entry.key != 'usage' || widget.record == null)
                _field(
                  entry.value,
                  raw[entry.key] ??
                      review[entry.key]?.toString() ??
                      (entry.key == 'usage'
                          ? (initialUsage == null
                                ? ''
                                : _stockGrams(initialUsage!))
                          : ''),
                  (v) => setState(() {
                    raw[entry.key] = v;
                    if (widget.record == null) review['_raw'] = {...raw};
                    _persist();
                  }),
                  number: true,
                ),
            if (widget.record == null)
              const Text('使用した豆の量は設定豆量を表示しています。実使用量が異なる場合は修正してください。'),
            _reviewWaterTotal(review, raw, s.brew.recipe.ice),
          ]),
        ),
        _housing(
          _stack([
            const Text(
              '味覚評価',
              style: TextStyle(color: _warm, fontWeight: FontWeight.bold),
            ),
            for (final metric in coffeeTaste) ...[
              _editableTasteRating(
                const {
                      'Acidity': '酸味',
                      'Bitterness': '苦味',
                      'Sweetness': '甘味',
                      'Body': 'コク',
                      'Aroma': '香り',
                      'Aftertaste': '余韻',
                      '雑味 (higher = stronger off-flavor)': '雑味',
                      'Overall balance': '全体のバランス',
                      'Overall satisfaction': '総合満足度',
                    }[metric] ??
                    metric,
                review[metric] as int?,
                offFlavor: metric.startsWith('雑味'),
                onChanged: (value) => _rate(metric, value),
              ),
              if (review['tasteOrigins'] is Map &&
                  coffeeMap(review['tasteOrigins'])[metric] is Map)
                Text(
                  coffeeMap(
                            coffeeMap(review['tasteOrigins'])[metric],
                          )['type'] ==
                          'manual'
                      ? '今回入力'
                      : '前回記録から引き継ぎ',
                  style: const TextStyle(color: _secondary, fontSize: 10),
                ),
            ],
            const Text(
              '雑味は数値が高いほど強い',
              style: TextStyle(color: _secondary, fontSize: 11),
            ),
            const Divider(color: _border),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  setState(() {
                    for (final metric in coffeeTaste) {
                      review[metric] = null;
                    }
                    review['tasteOrigins'] = <String, Object?>{};
                    review.remove('prefilledTaste');
                  });
                  _persist();
                },
                child: const Text('評価をクリア'),
              ),
            ),
            for (final entry in const {
              'notes': '抽出メモ',
              'taste': '味覚メモ',
              'adjustment': '次回の調整',
            }.entries)
              _field(entry.value, review[entry.key]?.toString() ?? '', (v) {
                review[entry.key] = v;
                _persist();
              }, lines: 3),
          ]),
        ),
        if (MediaQuery.viewInsetsOf(context).bottom > 0) _saveButton(),
        if (widget.record == null)
          _button('抽出記録を破棄', () async {
            if (!await _confirm(context, '抽出記録を破棄しますか？')) return;
            if (await c.discard() && context.mounted) Navigator.pop(context);
          }),
        if (error != null) Text(error!),
      ],
      footer: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : ColoredBox(color: _background, child: _saveButton()),
    );
  }

  Widget _saveButton() {
    final c = widget.c, s = widget.session;
    return _button(
      '抽出記録を保存',
      saving
          ? null
          : () async {
              setState(() => saving = true);
              try {
                for (final entry in raw.entries) {
                  review[entry.key] = entry.value.trim().isEmpty
                      ? null
                      : coffeeNumber(double.tryParse(entry.value));
                }
                if (widget.record == null) {
                  review['usage'] = raw.containsKey('usage')
                      ? (raw['usage']!.trim().isEmpty
                            ? null
                            : coffeeNumber(double.tryParse(raw['usage']!)))
                      : initialUsage;
                  review['usageSource'] = raw.containsKey('usage')
                      ? 'user'
                      : 'setting';
                }
                var stored = widget.record == null
                    ? await c.save({...review}..remove('_raw'))
                    : await c.change((state) {
                        final records = coffeeRows(state['logs']);
                        records.firstWhere((r) => r['id'] == s.id)['review'] =
                            review;
                        state['logs'] = records;
                      });
                if (!mounted) return;
                if (!stored &&
                    widget.record == null &&
                    c.stockConflict != null) {
                  final conflict = c.stockConflict!;
                  final choice = await showDialog<String>(
                    context: context,
                    builder: (context) => Theme(
                      data: _coffeeTheme(),
                      child: AlertDialog(
                        title: const Text('登録残量が不足しています'),
                        content: Text(
                          '登録残量 ${_stockGrams(conflict.stock)}g / 使用量 ${_stockGrams(conflict.usage)}g',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'correct'),
                            child: const Text('残量を修正して保存'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'skip'),
                            child: const Text('在庫を更新せず記録'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('レビューに戻る'),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (!mounted) return;
                  if (choice == null) return;
                  int? corrected;
                  if (choice == 'correct') {
                    corrected = await _stockDialog(
                      context,
                      s.brew.bean['name'] as String,
                      conflict.stock,
                      minimum: conflict.usage,
                    );
                    if (!mounted || corrected == null) return;
                  }
                  stored = await c.save(
                    {...review}..remove('_raw'),
                    correctedStock: corrected,
                    expectedStock: conflict.stock,
                    skipStock: choice == 'skip',
                  );
                  if (!mounted) return;
                  if (stored && choice == 'skip') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('抽出記録を保存しました。豆在庫は更新していません。'),
                      ),
                    );
                  }
                }
                if (stored) {
                  if (widget.record != null) {
                    Navigator.pop(context);
                  } else {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => _BrewDetail(c, s.id)),
                    );
                  }
                } else {
                  setState(() => error = c.error);
                }
              } catch (e) {
                if (mounted) setState(() => error = e.toString());
              } finally {
                if (mounted) setState(() => saving = false);
              }
            },
    );
  }
}

String _brewLine(CoffeeSession s) {
  final b = s.brew;
  return '${s.operationDate} · ${b.recipe.ice ? 'ICE' : 'HOT'} · ${b.strength}\n'
      '${b.grind.isEmpty ? 'GRIND UNRECORDED' : b.grind} · ${b.temperature}°C · ${coffeeTime(s.elapsed(0) ~/ 1000)}';
}

Widget _reviewDetails(CoffeeSession s) => _stack([
  Text(
    s.brew.bean['name'] as String,
    style: const TextStyle(color: _warm, fontSize: 21),
  ),
  Text(
    '${s.operationDate} · ${s.brew.recipe.ice ? 'アイス' : 'ホット'} · ${s.brew.strength}',
  ),
  Text(
    '挽き目 ${s.brew.grind.isEmpty ? '未記録' : s.brew.grind} · ${s.brew.temperature}°C',
  ),
  Text('レシピ ${s.brew.recipe.name} · 豆 ${s.brew.grams} g · 1:${s.brew.ratio}'),
  Text('目標湯量 ${s.brew.hot} g · 氷 ${s.brew.ice} g · 合計 ${s.brew.total} g'),
  Text('抽出時間 ${coffeeTime(s.elapsed(0) ~/ 1000)}'),
  Text('一時停止 ${coffeeTime(s.pauses ~/ 1000)}'),
  if (s.clockWarning) const Text('端末の時刻が変更されたため、計時が正確でない可能性があります。'),
]);

Widget _details(CoffeeSession s) => _stack([
  Text(
    s.brew.bean['name'] as String,
    style: const TextStyle(color: _warm, fontSize: 21),
  ),
  Text(_brewLine(s)),
  Text('Recipe: ${s.brew.recipe.name} · ${s.brew.grams} g · 1:${s.brew.ratio}'),
  Text(
    'Targets: ${s.brew.hot} g hot water + ${s.brew.ice} g ice = ${s.brew.total} g total',
  ),
  Text('Paused ${coffeeTime(s.pauses ~/ 1000)}'),
  if (s.clockWarning)
    const Text('CLOCK CHANGED · Elapsed time may be unreliable.'),
]);

class _BrewLog extends StatefulWidget {
  const _BrewLog(this.c);
  final CoffeeController c;
  @override
  State<_BrewLog> createState() => _BrewLogState();
}

class _BrewLogState extends State<_BrewLog> {
  String bean = '', mode = '';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final c = widget.c;
      final history = [
        for (final row in c.logs)
          (
            row: row,
            session: CoffeeSession.read(coffeeMap(row['session'])),
            review: coffeeMap(row['review']),
          ),
      ];
      final beans = {
        '': 'ALL BEANS',
        for (final b in c.beans) b['id'] as String: b['name'] as String,
      };
      for (final entry in history) {
        final snapshot = entry.session.brew.bean;
        beans.putIfAbsent(
          snapshot['id'] as String,
          () => snapshot['name'] as String,
        );
      }
      final entries = history.where((entry) {
        final s = entry.session;
        return (bean.isEmpty || s.brew.bean['id'] == bean) &&
            (mode.isEmpty || s.brew.recipe.ice == (mode == 'ICE'));
      }).toList();
      final latest = entries
          .where((entry) => coffeeTaste.any((key) => entry.review[key] is int))
          .firstOrNull;
      return _page('BREW LOG', [
        _choice('BEAN', bean, beans, (v) => setState(() => bean = v)),
        _choice('MODE', mode, {
          '': 'ALL',
          'HOT': 'HOT',
          'ICE': 'ICE',
        }, (v) => setState(() => mode = v)),
        _latestTaste(
          latest?.session,
          latest?.review,
          latest == null
              ? null
              : () => _open(context, _BrewDetail(c, latest.session.id)),
        ),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _housing(
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.session.brew.bean['name'] as String),
                subtitle: Text(
                  '${_brewLine(entry.session)}'
                  '${entry.review['Overall satisfaction'] == null ? '' : ' · SAT ${entry.review['Overall satisfaction']}/5'}',
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => _open(context, _BrewDetail(c, entry.session.id)),
              ),
            ),
          ),
        if (entries.isEmpty) const Text('NO BREWS RECORDED'),
      ]);
    },
  );
}

Widget _latestTaste(
  CoffeeSession? session,
  CoffeeJson? review,
  VoidCallback? open,
) {
  final brew = session?.brew;
  return Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: _housing(
      InkWell(
        onTap: open,
        child: _stack([
          _stationHeader('LATEST TASTE EVALUATION'),
          const Text('直近の味覚評価と抽出条件を確認します。'),
          const SizedBox(height: 8),
          if (session == null || brew == null || review == null)
            const Text('味覚評価はまだありません。')
          else ...[
            Text(
              '${session.operationDate} · ${brew.bean['name']}',
              style: const TextStyle(color: _warm, fontWeight: FontWeight.bold),
            ),
            Text(
              '${brew.recipe.ice ? 'ICE' : 'HOT'} · ${brew.grams} g · '
              '${brew.grind.isEmpty ? 'GRIND --' : 'GRIND ${brew.grind}'} · '
              '1:${brew.ratio} · ${coffeeTime(session.elapsed(0) ~/ 1000)}',
            ),
            const SizedBox(height: 8),
            for (final (index, label) in const [
              '酸味',
              '苦味',
              '甘味',
              'コク',
              '香り',
              '余韻',
              '雑味',
            ].indexed)
              _tasteRating(
                label,
                review[coffeeTaste[index]] as int?,
                offFlavor: index == 6,
              ),
            const Text(
              '雑味は数値が高いほど強い',
              style: TextStyle(color: _secondary, fontSize: 11),
            ),
            const SizedBox(height: 5),
            _tasteRating(
              '全体のバランス',
              review['Overall balance'] as int?,
              offFlavor: false,
            ),
            _tasteRating(
              '総合満足度',
              review['Overall satisfaction'] as int?,
              offFlavor: false,
            ),
          ],
        ]),
      ),
    ),
  );
}

Widget _tasteRating(
  String label,
  int? value, {
  required bool offFlavor,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 2),
  child: LayoutBuilder(
    builder: (context, constraints) {
      final stacked =
          label.length > 4 || MediaQuery.textScalerOf(context).scale(14) > 19;
      final bars = Row(
        children: [
          for (var i = 1; i <= 5; i++) ...[
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value != null && i <= value
                      ? Color(offFlavor ? 0xffbc8b58 : 0xffd7b28d)
                      : const Color(0xff211713),
                  border: Border.all(color: const Color(0xffb4987c)),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  '$i',
                  style: TextStyle(
                    fontSize: 9,
                    color: value != null && i <= value ? _lcdInk : _secondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          SizedBox(
            width: 24,
            child: Text(value?.toString() ?? '--', textAlign: TextAlign.right),
          ),
        ],
      );
      final name = Text(label, style: const TextStyle(fontSize: 11));
      return stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, bars],
            )
          : Row(
              children: [
                SizedBox(width: 52, child: name),
                Expanded(child: bars),
              ],
            );
    },
  ),
);

Widget _editableTasteRating(
  String label,
  int? value, {
  required bool offFlavor,
  required ValueChanged<int?> onChanged,
}) => Semantics(
  label: '$label ${value ?? '未評価'}',
  child: ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            label.length > 4 || MediaQuery.textScalerOf(context).scale(14) > 19;
        final segments = Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(value == i ? null : i),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: value != null && i <= value
                            ? (offFlavor
                                  ? const Color(0xffbc8b58)
                                  : const Color(0xffd7b28d))
                            : const Color(0xff211713),
                        border: Border.all(color: const Color(0xffb4987c)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: SizedBox(
                        height: 18,
                        child: Center(
                          child: Text(
                            '$i',
                            style: TextStyle(
                              fontSize: 11,
                              color: value != null && i <= value
                                  ? _lcdInk
                                  : _secondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: 26,
              child: Text(value?.toString() ?? '—', textAlign: TextAlign.right),
            ),
          ],
        );
        return stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(label), segments],
              )
            : Row(
                children: [
                  SizedBox(width: 52, child: Text(label)),
                  Expanded(child: segments),
                ],
              );
      },
    ),
  ),
);

class _BrewDetail extends StatelessWidget {
  const _BrewDetail(this.c, this.id);
  final CoffeeController c;
  final String id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final record = c.logs.where((r) => r['id'] == id).firstOrNull;
      if (record == null) {
        return _page('BREW RECORD', [const Text('RECORD REMOVED')]);
      }
      final s = CoffeeSession.read(coffeeMap(record['session']));
      final review = coffeeMap(record['review']);
      final beanId = s.brew.bean['id'];
      return _page('BREW RECORD', [
        _housing(_recordSummary(s)),
        _housing(_recordConditions(s)),
        _housing(_recordActuals(review)),
        if (review['tasteOrigins'] is Map)
          for (final entry in coffeeMap(review['tasteOrigins']).entries)
            Text(
              '${entry.key} · ${coffeeMap(entry.value)['type'] == 'manual' ? '今回入力' : '前回記録から引き継ぎ'}',
              style: const TextStyle(color: _secondary, fontSize: 11),
            ),
        if (review['usageSource'] == 'setting')
          const Text('使用豆量は抽出開始時の設定値です。', style: TextStyle(color: _secondary)),
        if (record['stockUpdateSkipped'] == true)
          const Text(
            'この記録では豆在庫を更新していません。',
            style: TextStyle(color: _secondary),
          ),
        _housing(
          _stack([
            const Text(
              '味覚評価',
              style: TextStyle(color: _warm, fontWeight: FontWeight.bold),
            ),
            for (final (index, label) in const [
              '酸味',
              '苦味',
              '甘味',
              'コク',
              '香り',
              '余韻',
              '雑味',
            ].indexed)
              _tasteRating(
                label,
                review[coffeeTaste[index]] as int?,
                offFlavor: index == 6,
              ),
            const Text(
              '雑味は数値が高いほど強い',
              style: TextStyle(color: _secondary, fontSize: 11),
            ),
            const Divider(color: _border),
            _tasteRating(
              '全体のバランス',
              review['Overall balance'] as int?,
              offFlavor: false,
            ),
            _tasteRating(
              '総合満足度',
              review['Overall satisfaction'] as int?,
              offFlavor: false,
            ),
          ]),
        ),
        _housing(
          ExpansionTile(
            title: const Text('抽出工程・メモ'),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              for (final (index, stage) in s.brew.recipe.stages.indexed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${stage.name} · ${coffeeTime(stage.start)}–${coffeeTime(stage.end)} · ${s.brew.targets[index]} g',
                  ),
                ),
              for (final key in ['notes', 'taste', 'adjustment'])
                if (review[key] case final value?
                    when value.toString().isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('$key: $value'),
                  ),
            ],
          ),
        ),
        _coffeeAction(
          'この抽出条件で淹れる',
          Symbols.coffee,
          () => _open(context, _BrewSettings(c, previous: s.brew)),
          primary: true,
        ),
        _coffeePair(
          _coffeeAction(
            'お気に入り登録',
            Symbols.star,
            () => c.change((state) {
              final beans = coffeeRows(state['beans']);
              final bean = beans.where((b) => b['id'] == beanId).firstOrNull;
              if (bean == null) {
                throw const FormatException('豆が削除されています。');
              }
              bean['favorite'] = s.brew.conditions;
              state['beans'] = beans;
            }),
          ),
          _coffeeAction(
            '同じ豆の記録を比較',
            Symbols.bar_chart,
            () => _open(
              context,
              _page('同じ豆の記録を比較', [
                for (final r in c.logs)
                  if (CoffeeSession.read(
                        coffeeMap(r['session']),
                      ).brew.bean['id'] ==
                      beanId)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _housing(
                        _stack([
                          _details(CoffeeSession.read(coffeeMap(r['session']))),
                          for (final (i, label) in const [
                            '酸味',
                            '苦味',
                            '甘味',
                            'コク',
                            '香り',
                            '余韻',
                            '雑味',
                            '全体のバランス',
                            '総合満足度',
                          ].indexed)
                            _tasteRating(
                              label,
                              coffeeMap(r['review'])[coffeeTaste[i]] as int?,
                              offFlavor: i == 6,
                            ),
                        ]),
                      ),
                    ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (record['waterLogged'] == null)
          _coffeeAction(
            '水分記録に追加\n実際に飲んだブラックコーヒー',
            Symbols.water_drop,
            c.busy
                ? null
                : () async {
                    var value = '';
                    final amount = await showDialog<int>(
                      context: context,
                      builder: (context) => Theme(
                        data: _coffeeTheme(),
                        child: AlertDialog(
                          title: const Text('実際に飲んだブラックコーヒー'),
                          content: _field(
                            '飲んだ量（ml）',
                            '',
                            (v) => value = v,
                            number: true,
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('キャンセル'),
                            ),
                            TextButton(
                              onPressed: () {
                                final ml = int.tryParse(value);
                                if (ml != null && ml > 0) {
                                  Navigator.pop(context, ml);
                                }
                              },
                              child: const Text('水分記録に追加'),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (amount != null) await c.logWater(id, amount);
                  },
          )
        else
          Text('水分記録済み · ${coffeeMap(record['waterLogged'])['ml']} ml'),
        const Divider(color: _border),
        _coffeePair(
          _coffeeAction(
            '記録を編集',
            Symbols.edit,
            () => _open(context, _Review(c, s, record: record)),
          ),
          _coffeeAction('記録を削除', Symbols.delete_outline, () async {
            if (!await _confirm(context, 'この抽出記録を削除しますか？ 豆の在庫と水分記録は変更されません。')) {
              return;
            }
            final done = await c.change(
              (state) => state['logs'] = coffeeRows(
                state['logs'],
              ).where((r) => r['id'] != id).toList(),
            );
            if (done && context.mounted) Navigator.pop(context);
          }, destructive: true),
        ),
        _error(c),
      ]);
    },
  );
}

Widget _recordSummary(CoffeeSession s) => _stack([
  Text(
    s.brew.bean['name'] as String,
    style: const TextStyle(
      color: _warm,
      fontSize: 21,
      fontWeight: FontWeight.bold,
    ),
  ),
  Text(
    '${s.operationDate} · ${s.brew.recipe.ice ? 'ICE' : 'HOT'} · ${s.brew.strength} · ${coffeeTime(s.elapsed(0) ~/ 1000)}',
  ),
]);

Widget _recordConditions(CoffeeSession s) => _stack([
  const Text(
    '抽出条件',
    style: TextStyle(color: _warm, fontWeight: FontWeight.bold),
  ),
  Row(
    children: [
      Expanded(child: _lcd('豆量', '${s.brew.grams} g')),
      const SizedBox(width: 6),
      Expanded(child: _lcd('挽き目', s.brew.grind.isEmpty ? '—' : s.brew.grind)),
      const SizedBox(width: 6),
      Expanded(child: _lcd('湯温', '${s.brew.temperature}°C')),
      const SizedBox(width: 6),
      Expanded(child: _lcd('比率', '1:${s.brew.ratio}')),
    ],
  ),
  Text(
    'レシピ ${s.brew.recipe.name} · 目標湯量 ${s.brew.hot} g · 氷 ${s.brew.ice} g · 合計 ${s.brew.total} g',
  ),
]);

Widget _recordActuals(CoffeeJson review) => _stack([
  const Text(
    '抽出実績',
    style: TextStyle(color: _warm, fontWeight: FontWeight.bold),
  ),
  Row(
    children: [
      Expanded(child: _lcd('使用湯量', '${review['water'] ?? '—'} g')),
      const SizedBox(width: 6),
      Expanded(child: _lcd('使用氷量', '${review['ice'] ?? '—'} g')),
      const SizedBox(width: 6),
      Expanded(child: _lcd('出来上がり重量', '${review['yield'] ?? '—'} g')),
      const SizedBox(width: 6),
      Expanded(child: _lcd('使用豆量', '${review['usage'] ?? '—'} g')),
    ],
  ),
]);
