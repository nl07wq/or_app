import 'package:flutter/material.dart';

import '../../operation_date/services/japanese_holiday_reference_service.dart';
import '../models/food_catalog_models.dart';
import 'food_thumbnail.dart';
import '../services/food_japanese_holidays.dart';

const _shell = Color(0xffb7b09a);
const _panel = Color(0xffc9c3ad);
const _tile = Color(0xffe9e1ca);
const _dark = Color(0xff36402f);
const _ink = Color(0xff364031);
const _muted = Color(0xff737764);
const _line = Color(0xffa29d86);
const _selected = Color(0xffc7c6af);

Widget _label(String text, double size, Color color, {bool bold = false}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        style: TextStyle(
          fontFamily: 'IBMPlexMono',
          fontFamilyFallback: const ['MPlus1Code'],
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          decoration: TextDecoration.none,
        ),
      ),
    );

class _Frame extends StatelessWidget {
  const _Frame({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: _shell,
    insetPadding: const EdgeInsets.all(12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: _dark,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label(title, 19, const Color(0xfff2ebd6), bold: true),
                _label(subtitle, 10, const Color(0xffbfc4ad)),
              ],
            ),
          ),
          Flexible(child: child),
        ],
      ),
    ),
  );
}

class FoodThumbnailPicker extends StatefulWidget {
  const FoodThumbnailPicker({super.key, required this.initial});
  final FoodVisualKey? initial;
  @override
  State<FoodThumbnailPicker> createState() => _FoodThumbnailPickerState();
}

class _FoodThumbnailPickerState extends State<FoodThumbnailPicker> {
  late FoodVisualKey? selected = widget.initial;
  static const choices = <FoodVisualKey?>[
    null,
    FoodVisualKey.meat,
    FoodVisualKey.fish,
    FoodVisualKey.egg,
    FoodVisualKey.dairy,
    FoodVisualKey.grain,
    FoodVisualKey.vegetable,
    FoodVisualKey.fruit,
    FoodVisualKey.snack,
    FoodVisualKey.drink,
    FoodVisualKey.condiment,
    FoodVisualKey.protein,
    FoodVisualKey.plate,
    FoodVisualKey.soup,
    FoodVisualKey.surimi,
    FoodVisualKey.riceBall,
    FoodVisualKey.noodles,
    FoodVisualKey.bread,
    FoodVisualKey.friedFood,
  ];
  String name(FoodVisualKey? key) =>
      key == null ? 'NOT SET' : foodVisualKeyLabel(key);

  @override
  Widget build(BuildContext context) => _Frame(
    title: 'FOOD ENTRY',
    subtitle: 'FIELD SUPPLY',
    child: LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
        final tileHeight = 69.0 + (scale - 1).clamp(0.0, 2.0) * 13;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 382,
            child: Container(
              color: _panel,
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: const Color(0xff283a2a),
                    padding: const EdgeInsets.all(10),
                    child: _label(
                      'SELECT THUMBNAIL',
                      19,
                      const Color(0xffeee6d0),
                      bold: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var row = 0; row < 4; row++) ...[
                    Row(
                      children: [
                        for (var col = 0; col < 5; col++) ...[
                          if (col > 0) const SizedBox(width: 6),
                          Expanded(
                            child: row * 5 + col < choices.length
                                ? _choice(choices[row * 5 + col], tileHeight)
                                : SizedBox(height: tileHeight),
                          ),
                        ],
                      ],
                    ),
                    if (row < 3) const SizedBox(height: 6),
                  ],
                  const SizedBox(height: 10),
                  Center(
                    child: SizedBox(
                      width: 90,
                      height: 44,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: _dark,
                          foregroundColor: _tile,
                        ),
                        onPressed: () => Navigator.pop(
                          context,
                          FoodThumbnailResult(selected),
                        ),
                        child: _label(
                          'DONE',
                          14,
                          const Color(0xfff2ebd6),
                          bold: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _choice(FoodVisualKey? key, double height) {
    final active = selected == key;
    return Semantics(
      button: true,
      selected: active,
      label: '${name(key)} thumbnail',
      child: Material(
        color: active ? _selected : _tile,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: active ? const Color(0xff68775b) : const Color(0xffaea78e),
            width: active ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('food-thumbnail-choice-${key?.stableId ?? 'not-set'}'),
          borderRadius: BorderRadius.circular(6),
          onTap: () => setState(() => selected = key),
          child: SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FoodThumbnail(visualKey: key, size: 47, baseCampArtwork: true),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _label(name(key), 10, _ink, bold: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// A result wrapper distinguishes DONE with NOT SET from dismissal.
class FoodThumbnailResult {
  const FoodThumbnailResult(this.key);
  final FoodVisualKey? key;
}

class FoodRecordDatePicker extends StatefulWidget {
  const FoodRecordDatePicker({
    super.key,
    required this.initial,
    required this.first,
    required this.last,
    this.today,
  });
  final DateTime initial, first, last;
  final DateTime? today;
  @override
  State<FoodRecordDatePicker> createState() => _FoodRecordDatePickerState();
}

class _FoodRecordDatePickerState extends State<FoodRecordDatePicker> {
  JapaneseHolidaySnapshot? _holidays;
  @override
  void initState() {
    super.initState();
    JapaneseHolidayReferenceService.instance.load().then((status) {
      if (mounted && status.snapshot != null) {
        setState(() => _holidays = status.snapshot);
      }
    });
  }

  bool _holiday(DateTime date) {
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final match = _holidays?.classify(key);
    return match == JapaneseHolidayMatch.holiday ||
        ((match == null || match == JapaneseHolidayMatch.unavailable) &&
            FoodJapaneseHolidays.isHoliday(date));
  }

  late DateTime selected = DateUtils.dateOnly(widget.initial);
  late DateTime month = DateTime(selected.year, selected.month);
  DateTime get today => DateUtils.dateOnly(widget.today ?? DateTime.now());
  static const months = [
    'JANUARY',
    'FEBRUARY',
    'MARCH',
    'APRIL',
    'MAY',
    'JUNE',
    'JULY',
    'AUGUST',
    'SEPTEMBER',
    'OCTOBER',
    'NOVEMBER',
    'DECEMBER',
  ];
  static const days = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];
  bool allowed(DateTime d) =>
      !d.isBefore(DateUtils.dateOnly(widget.first)) &&
      !d.isAfter(DateUtils.dateOnly(widget.last));
  void choose(DateTime d) {
    if (!allowed(d)) return;
    setState(() {
      selected = d;
      month = DateTime(d.year, d.month);
    });
  }

  void move(int delta) {
    final next = DateTime(month.year, month.month + delta);
    if (!next.isAfter(widget.last) &&
        !DateTime(next.year, next.month + 1).isBefore(widget.first)) {
      setState(() => month = next);
    }
  }

  Widget box(Widget child, {Color color = _tile, double radius = 8}) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      );
  Widget action(String text, VoidCallback? onTap, {bool primary = false}) =>
      TextButton(
        style: TextButton.styleFrom(
          backgroundColor: primary ? _dark : _tile,
          foregroundColor: primary ? const Color(0xfff2ebd6) : _ink,
          minimumSize: const Size(0, 44),
        ),
        onPressed: onTap,
        child: _label(
          text,
          13,
          primary ? const Color(0xfff2ebd6) : _ink,
          bold: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final offset = month.weekday % 7;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final rows = (offset + count + 6) ~/ 7;
    return _Frame(
      title: 'SELECT DATE',
      subtitle: 'FOOD RECORD / CALENDAR',
      child: LayoutBuilder(
        builder: (context, limits) {
          // Keep the seven-column calendar intact on short screens.
          final width = limits.maxWidth;
          final cell = ((width - 28) / 7).clamp(28.0, 52.0);
          return SingleChildScrollView(
            child: Container(
              color: _panel,
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  box(
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('SELECTED DATE', 11, _muted),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    children: [
                                      _label(
                                        '${months[selected.month - 1].substring(0, 3)} ${selected.day}',
                                        27,
                                        _ink,
                                        bold: true,
                                      ),
                                      const SizedBox(width: 6),
                                      _label(
                                        '${selected.year} / ${days[selected.weekday % 7]}',
                                        13,
                                        _muted,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          action(
                            'TODAY',
                            allowed(today) ? () => choose(today) : null,
                            primary: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  box(
                    Row(
                      children: [
                        action('‹', () => move(-1)),
                        Expanded(
                          child: _label(
                            '${months[month.month - 1]} ${month.year}',
                            14,
                            _ink,
                            bold: true,
                          ),
                        ),
                        action('›', () => move(1)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  box(
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          box(
                            Row(
                              children: [
                                for (var i = 0; i < 7; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                      ),
                                      child: _label(
                                        days[i].substring(0, 1),
                                        12,
                                        i == 0
                                            ? const Color(0xffffa19a)
                                            : i == 6
                                            ? const Color(0xff98caff)
                                            : const Color(0xfff2ebd6),
                                        bold: true,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            color: _dark,
                            radius: 6,
                          ),
                          for (var row = 0; row < rows; row++)
                            Row(
                              children: [
                                for (var col = 0; col < 7; col++)
                                  Expanded(
                                    child: Builder(
                                      builder: (context) {
                                        final day = row * 7 + col - offset + 1;
                                        if (day < 1 || day > count) {
                                          return SizedBox(height: cell);
                                        }
                                        final date = DateTime(
                                          month.year,
                                          month.month,
                                          day,
                                        );
                                        final active = DateUtils.isSameDay(
                                          date,
                                          selected,
                                        );
                                        final isToday = DateUtils.isSameDay(
                                          date,
                                          today,
                                        );
                                        final dayColor =
                                            _holiday(date) || col == 0
                                            ? const Color(0xffa52d28)
                                            : col == 6
                                            ? const Color(0xff245c9c)
                                            : _ink;
                                        return Semantics(
                                          selected: active,
                                          button: true,
                                          child: InkWell(
                                            onTap: allowed(date)
                                                ? () => choose(date)
                                                : null,
                                            child: Container(
                                              height: cell,
                                              margin: const EdgeInsets.all(1),
                                              decoration: BoxDecoration(
                                                color: active
                                                    ? _dark
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: active
                                                    ? Border.all(color: _line)
                                                    : null,
                                              ),
                                              alignment: Alignment.center,
                                              child: Stack(
                                                alignment: Alignment.center,
                                                children: [
                                                  FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: _label(
                                                      '$day',
                                                      15,
                                                      active
                                                          ? (_holiday(date) ||
                                                                    col == 0
                                                                ? const Color(
                                                                    0xffffa19a,
                                                                  )
                                                                : col == 6
                                                                ? const Color(
                                                                    0xff98caff,
                                                                  )
                                                                : const Color(
                                                                    0xfff2ebd6,
                                                                  ))
                                                          : allowed(date)
                                                          ? dayColor
                                                          : _muted,
                                                      bold: active,
                                                    ),
                                                  ),
                                                  if (isToday)
                                                    Positioned(
                                                      bottom: 2,
                                                      child: Container(
                                                        width: 5,
                                                        height: 5,
                                                        decoration: BoxDecoration(
                                                          color: active
                                                              ? const Color(
                                                                  0xfff2ebd6,
                                                                )
                                                              : const Color(
                                                                  0xffad7130,
                                                                ),
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      for (final (symbol, label, color) in const [
                        ('●', 'TODAY', Color(0xffad7130)),
                        ('■', 'SELECTED', _dark),
                        ('●', 'SUN', Color(0xffa52d28)),
                        ('●', 'HOLIDAY', Color(0xffa52d28)),
                      ])
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              symbol,
                              style: TextStyle(
                                fontFamily: 'IBMPlexMono',
                                fontFamilyFallback: const ['MPlus1Code'],
                                color: color,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(width: 3),
                            _label(label, 9, _muted),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: action('CANCEL', () => Navigator.pop(context)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: action(
                          'OK',
                          () => Navigator.pop(context, selected),
                          primary: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
