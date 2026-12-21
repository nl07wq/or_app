import 'package:flutter/material.dart';

/// Shared presentation for the calendar and food record date selector.
class MonthlyCommandDay extends StatelessWidget {
  const MonthlyCommandDay({
    super.key,
    required this.date,
    required this.selected,
    required this.today,
    required this.holiday,
    required this.onTap,
    this.scheduleCount = 0,
    this.reminderCount = 0,
    this.cellKey,
    this.todayKey,
  });

  final DateTime date;
  final bool selected, today, holiday;
  final int scheduleCount, reminderCount;
  final VoidCallback? onTap;
  final Key? cellKey, todayKey;

  static const surface = Color(0xfff0f3e7);
  static const ink = Color(0xff344a3a);
  static const muted = Color(0xff526b59);
  static const accent = Color(0xff587761);
  static const outline = Color(0xffa9b99e);
  static const sunday = Color(0xffa43532);
  static const saturday = Color(0xff315e93);

  @override
  Widget build(BuildContext context) {
    final dayInk = holiday || date.weekday == DateTime.sunday
        ? sunday
        : date.weekday == DateTime.saturday
        ? saturday
        : ink;
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${date.year}/${date.month}/${date.day}${today ? ', 今日' : ''}${holiday ? ', 祝日' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          key:
              cellKey ??
              ValueKey(
                'monthly-command-cell-${date.year}-${date.month}-${date.day}',
              ),
          margin: const EdgeInsets.all(2),
          decoration: selected
              ? BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(6),
                )
              : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: onTap == null
                                ? muted
                                : selected
                                ? (dayInk == ink
                                      ? surface
                                      : dayInk == sunday
                                      ? const Color(0xffffb3a8)
                                      : const Color(0xffa8ceff))
                                : dayInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 7,
                    child: Center(
                      child: today
                          ? Container(
                              key:
                                  todayKey ??
                                  ValueKey(
                                    'monthly-today-${date.year}-${date.month}-${date.day}',
                                  ),
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: selected ? surface : accent,
                              ),
                            )
                          : null,
                    ),
                  ),
                  if (scheduleCount + reminderCount > 0)
                    SizedBox(
                      height: 12,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$scheduleCount│$reminderCount',
                          style: TextStyle(
                            fontSize: 9,
                            color: selected ? surface : muted,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class MonthlyCommandSurface extends StatelessWidget {
  const MonthlyCommandSurface({
    super.key,
    required this.margin,
    required this.child,
  });
  final EdgeInsetsGeometry margin;
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      colorScheme: Theme.of(context).colorScheme.copyWith(
        primary: MonthlyCommandDay.accent,
        onPrimary: MonthlyCommandDay.surface,
        surface: const Color(0xffd8dfcb),
        surfaceContainer: MonthlyCommandDay.surface,
        surfaceContainerHighest: MonthlyCommandDay.surface,
        onSurface: MonthlyCommandDay.ink,
        onSurfaceVariant: MonthlyCommandDay.muted,
        outline: MonthlyCommandDay.outline,
        error: MonthlyCommandDay.sunday,
      ),
      textTheme: monthlyCommandInkTextTheme(Theme.of(context).textTheme),
    ),
    child: Padding(
      padding: margin,
      child: ColoredBox(
        color: const Color(0xffd8dfcb),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: MonthlyCommandDay.ink),
          child: child,
        ),
      ),
    ),
  );
}

/// The dark app theme supplies explicit white text colors. Override every
/// inherited style on the light calendar surface, including labels and dates.
TextTheme monthlyCommandInkTextTheme(TextTheme source) {
  TextStyle? ink(TextStyle? style) =>
      style?.copyWith(color: MonthlyCommandDay.ink);
  return source.copyWith(
    displayLarge: ink(source.displayLarge),
    displayMedium: ink(source.displayMedium),
    displaySmall: ink(source.displaySmall),
    headlineLarge: ink(source.headlineLarge),
    headlineMedium: ink(source.headlineMedium),
    headlineSmall: ink(source.headlineSmall),
    titleLarge: ink(source.titleLarge),
    titleMedium: ink(source.titleMedium),
    titleSmall: ink(source.titleSmall),
    bodyLarge: ink(source.bodyLarge),
    bodyMedium: ink(source.bodyMedium),
    bodySmall: ink(source.bodySmall),
    labelLarge: ink(source.labelLarge),
    labelMedium: ink(source.labelMedium),
    labelSmall: ink(source.labelSmall),
  );
}
