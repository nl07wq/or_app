import 'package:flutter/material.dart';

import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/base_camp_retro_terminal.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/activity_data.dart';
import '../../core/models/digestive_event.dart';
import '../../core/widgets/history/history_delete_dialog.dart';
import '../../core/widgets/ambient_page_scaffold.dart';
import '../../core/widgets/dashboard_glass_card.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/widgets/confirmed_log_message.dart';
import '../../core/state/app_initialization_state.dart';
import 'activity_entry_page.dart';
import 'models/activity_summary_state.dart';
import 'repository/activity_repository.dart';
import 'services/activity_digestive_record_presentation.dart';
import 'widgets/activity_mechanical_counter_title.dart';
import 'widgets/activity_mechanical_back_button.dart';
import 'widgets/activity_ambient_kinetic_field.dart';
import 'widgets/activity_clipboard.dart';
import '../../core/models/bowel_movement_record.dart';
import '../../core/models/bowel_amount.dart';

class ActivityHistoryPage extends StatefulWidget {
  const ActivityHistoryPage({super.key});
  @override
  State<ActivityHistoryPage> createState() => _ActivityHistoryPageState();
}

class _ActivityHistoryPageState extends State<ActivityHistoryPage> {
  final _repository = const LocalActivityRepository();
  late Future<List<ActivityData>> _records;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _records = _repository.getAll();

  Future<void> _delete(ActivityData data) async {
    final confirmed = await showHistoryDeleteDialog(context, title: '活動記録');
    if (!confirmed) return;
    try {
      await deleteActivity(data.date);
    } on ConfirmedDailyLogException catch (error) {
      if (mounted) showConfirmedLogMessage(context, error);
      return;
    }
    _reload();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.paddingOf(context);
    final baseCamp = BaseCampPresentation.isActive(context);
    final screen = BaseCampRetroTerminalScreen(
      screenKey: 'activity-record',
      child: AmbientPageScaffold(
        appBar: operationAppBar(
          context,
          centerTitle: true,
          backgroundColor: baseCamp
              ? const Color(0xff242e25)
              : Colors.transparent,
          foregroundColor: baseCamp ? const Color(0xffe9dfc5) : null,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          forceMaterialTransparency: !baseCamp,
          leading: Navigator.canPop(context)
              ? (PresentationCapabilities.staticAppBarOf(context)
                    ? const ClassicBackButton()
                    : const ActivityMechanicalBackButton())
              : null,
          title: baseCamp || PresentationCapabilities.staticAppBarOf(context)
              ? const Text('ACTIVITY RECORD')
              : const ActivityMechanicalCounterTitle(title: 'ACTIVITY RECORD'),
        ),
        ambient: (_) => baseCamp
            ? const SizedBox.shrink()
            : const ActivityAmbientBackground(),
        body: FutureBuilder<List<ActivityData>>(
          future: _records,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(_reload),
                  child: const Text('記録を再読み込み'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final records = snapshot.data!;
            if (records.isEmpty) {
              return const Center(child: Text('No Activity Records'));
            }

            Widget buildPlate(BuildContext context, int index) {
              final data = records[index];
              final previousCarryOver = _findPreviousCarryOver(
                records,
                data.date,
              );
              final officialSteps = data.stepsEntered
                  ? data.officialStepsFor(previousCarryOver)
                  : null;
              final plate = _ActivityRecordPlate(
                data: data,
                officialSteps: officialSteps ?? 0,
                previousCarryOver: previousCarryOver,
                formatSteps: _formatSteps,
                compact: baseCamp,
                onEdit: appInitializationController.value.isReadOnly
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ActivityEntryPage(initialData: data),
                          ),
                        );
                        _reload();
                        setState(() {});
                      },
                onDelete: appInitializationController.value.isReadOnly
                    ? null
                    : () => _delete(data),
              );
              return baseCamp
                  ? Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xffe7dfc2),
                        border: Border.all(color: const Color(0xff879378)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: plate,
                    )
                  : DashboardGlassCard(child: plate);
            }

            final padding = EdgeInsets.fromLTRB(
              baseCamp ? 17 : 16,
              viewPadding.top + kToolbarHeight + 16,
              baseCamp ? 17 : 16,
              viewPadding.bottom + 16,
            );
            if (baseCamp) {
              return ListView(
                padding: padding,
                children: [
                  ActivityClipboard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var index = 0;
                          index < records.length;
                          index++
                        ) ...[
                          if (index > 0) const SizedBox(height: 12),
                          buildPlate(context, index),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: padding,
              itemCount: records.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: buildPlate,
            );
          },
        ),
      ),
    );
    return baseCamp
        ? ColoredBox(color: const Color(0xff171d17), child: screen.child)
        : screen;
  }

  String _formatSteps(int steps) => steps.toString().replaceAllMapped(
    RegExp(r'(?<!^)(?=(\d{3})+$)'),
    (_) => ',',
  );

  int _findPreviousCarryOver(List<ActivityData> records, DateTime date) {
    final previousDate = DateTime(date.year, date.month, date.day - 1);
    for (final record in records) {
      if (record.date.year == previousDate.year &&
          record.date.month == previousDate.month &&
          record.date.day == previousDate.day) {
        return record.carryOver;
      }
    }
    return 0;
  }
}

class _ActivityRecordPlate extends StatelessWidget {
  const _ActivityRecordPlate({
    required this.data,
    required this.officialSteps,
    required this.previousCarryOver,
    required this.formatSteps,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
  });
  final ActivityData data;
  final int officialSteps, previousCarryOver;
  final String Function(int) formatSteps;
  final VoidCallback? onEdit, onDelete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final date =
        '${data.date.year}-${data.date.month.toString().padLeft(2, '0')}-${data.date.day.toString().padLeft(2, '0')}';
    final digestive = data.digestiveEvents;
    final event = digestive != null && digestive.length == 1
        ? digestive.single
        : null;
    if (compact) {
      final events = data.digestiveEvents;
      final legacy = data.bowelMovement;
      const ink = ActivityClipboard.ink;
      return DefaultTextStyle.merge(
        style: const TextStyle(color: ink),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xffe1dfc5),
                    border: Border.all(color: const Color(0xff879378)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${data.date.day}',
                        style: const TextStyle(
                          color: ink,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${data.date.month}月',
                        style: const TextStyle(color: ink, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        date,
                        style: const TextStyle(color: ink, fontSize: 11),
                      ),
                      Text(
                        data.stepsEntered
                            ? '${formatSteps(officialSteps)} 歩'
                            : '未計測',
                        style: const TextStyle(
                          color: ink,
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Text(
              'OFFICIAL STEPS',
              style: TextStyle(color: ink, fontSize: 10),
            ),
            Text(
              '実測 ${data.stepsEntered ? formatSteps(data.measuredSteps) : '未計測'} · 繰越 +${formatSteps(data.carryOver)} / 控除 −${formatSteps(previousCarryOver)}',
              style: const TextStyle(color: ink, fontSize: 12),
            ),
            const SizedBox(height: 5),
            if (events != null && events.isNotEmpty)
              for (final item in events) ...[
                ActivityDigestiveValues(
                  amount: DigestiveEvent.amountLabel(item.amount),
                  shape: item.shape == null
                      ? '—'
                      : DigestiveEvent.shapeLabel(item.shape!),
                  relief: item.relief == null
                      ? '—'
                      : DigestiveEvent.reliefLabel(item.relief!),
                ),
                const SizedBox(height: 5),
              ]
            else
              ActivityDigestiveValues(
                amount: events != null
                    ? '未入力'
                    : switch (legacy.status) {
                        BowelMovementStatus.none => 'なし',
                        BowelMovementStatus.unconfirmed => '未入力',
                        BowelMovementStatus.recorded =>
                          legacy.amount != null
                              ? BowelAmount.fromValue(legacy.amount!).label
                              : '記録あり',
                      },
                shape:
                    events == null &&
                        legacy.shape != null &&
                        legacy.shape! >= 1 &&
                        legacy.shape! <= 3
                    ? DigestiveEvent.shapeLabel(legacy.shape!)
                    : '—',
                relief: '—',
              ),
            if (data.note?.isNotEmpty ?? false)
              Text('メモ  ${data.note}', style: const TextStyle(color: ink)),
            const Divider(height: 1, color: Color(0xff879378)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: '編集',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, color: ink),
                ),
                IconButton(
                  tooltip: '削除',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, color: ink),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(date, style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: onEdit,
            ).actionableFeedback(),
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              tooltip: 'Delete',
              onPressed: onDelete,
            ).actionableFeedback(),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'OFFICIAL STEPS',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(letterSpacing: 1),
        ),
        Text(
          '${formatSteps(officialSteps)} steps',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        _ActivityDetail(
          'MEASURED STEPS',
          data.stepsEntered
              ? '${formatSteps(data.measuredSteps)} steps'
              : '未計測',
        ),
        _ActivityDetail(
          'CARRY OVER / ADJUSTMENT',
          '＋${formatSteps(data.carryOver)} / −${formatSteps(previousCarryOver)} steps',
        ),
        const SizedBox(height: 10),
        Text(
          'DIGESTIVE',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(letterSpacing: 1),
        ),
        const SizedBox(height: 5),
        if (event != null)
          Row(
            key: const Key('activity-record-digestive-horizontal'),
            children: [
              Expanded(
                child: _DigestiveValue(
                  'AMOUNT',
                  DigestiveEvent.amountLabel(event.amount),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _DigestiveValue(
                  'SHAPE',
                  event.shape == null
                      ? '未計測'
                      : DigestiveEvent.shapeLabel(event.shape!),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _DigestiveValue(
                  'RELIEF',
                  event.relief == null
                      ? '未計測'
                      : DigestiveEvent.reliefLabel(event.relief!),
                ),
              ),
            ],
          )
        else
          Text(
            ActivityDigestiveRecordPresentation.format(data),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        if (data.note?.isNotEmpty ?? false) ...[
          const SizedBox(height: 10),
          Text(
            'MEMO',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(letterSpacing: 1),
          ),
          Text(data.note!, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class _ActivityDetail extends StatelessWidget {
  const _ActivityDetail(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}

class _DigestiveValue extends StatelessWidget {
  const _DigestiveValue(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: classicTerminal
            ? Theme.of(context).colorScheme.surfaceContainer
            : Theme.of(context).colorScheme.surface.withValues(alpha: .26),
        borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
        border: Border.all(
          color: classicTerminal
              ? Theme.of(context).colorScheme.outline
              : Theme.of(
                  context,
                ).colorScheme.outlineVariant.withValues(alpha: .5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
