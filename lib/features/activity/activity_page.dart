import 'package:flutter/material.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/services/persistence_access.dart';
import '../../core/state/app_initialization_state.dart';

import '../../core/widgets/operation_button.dart';
import '../../core/widgets/ambient_page_scaffold.dart';
import '../../core/widgets/operation_description.dart';
import '../../core/widgets/section_header.dart';
import '../../core/navigation/app_routes.dart';
import 'widgets/activity_clipboard.dart';
import '../repositories/app_repository_container.dart';
import '../repositories/repository_exception.dart';
import '../operation_date/services/operation_date_service.dart';
import '../themes/base_camp/base_camp_facility_assets.dart';
import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';

import 'activity_entry_page.dart';
import 'activity_history_page.dart';
import 'models/activity_draft.dart';
import 'repository/activity_repository.dart';
import 'services/activity_draft_finalize_service.dart';
import 'widgets/activity_draft_recovery_dialog.dart';
import 'widgets/activity_mechanical_counter_title.dart';
import 'widgets/activity_mechanical_back_button.dart';
import 'widgets/activity_ambient_kinetic_field.dart';

class ActivityPage extends StatefulWidget {
  final OperationDateService operationDateService;

  const ActivityPage({
    super.key,
    this.operationDateService = const OperationDateService(),
  });

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  bool _draftNoticeShown = false;
  late Future<bool> _activityExists;
  late Future<
    ({
      DateTime date,
      int? steps,
      bool activityExists,
      bool dailyLogLocked,
      bool dailyLogConfirmed,
    })
  >
  _clipboardSummary;

  @override
  void initState() {
    super.initState();
    _activityExists = _currentActivityExists();
    _clipboardSummary = _loadClipboardSummary();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showPastDraftsOnce();
    });
  }

  Future<bool> _currentActivityExists() async {
    final operationDate = DateTime.parse(
      (await widget.operationDateService.current()).value,
    );
    return await const LocalActivityRepository().findByDate(operationDate) !=
        null;
  }

  void _refreshActivityEntry() {
    setState(() {
      _activityExists = _currentActivityExists();
      _clipboardSummary = _loadClipboardSummary();
    });
  }

  Future<
    ({
      DateTime date,
      int? steps,
      bool activityExists,
      bool dailyLogLocked,
      bool dailyLogConfirmed,
    })
  >
  _loadClipboardSummary() async {
    final date = DateTime.parse(
      (await widget.operationDateService.current()).value,
    );
    const repository = LocalActivityRepository();
    final record = await repository.findByDate(date);
    final dailyLogLocked = await DailyLogMutationGuard.isDateConfirmed(date);
    final dailyLogConfirmed =
        (await DailyLogMutationGuard.getLifecycleProjection(date)).isFinalized;
    final previous = await repository.findByDate(
      DateTime(date.year, date.month, date.day - 1),
    );
    return (
      date: date,
      activityExists: record != null,
      dailyLogLocked: dailyLogLocked,
      dailyLogConfirmed: dailyLogConfirmed,
      steps: record == null || !record.stepsEntered
          ? null
          : record.officialStepsFor(previous?.carryOver ?? 0),
    );
  }

  Future<void> _openEntry([DateTime? date]) async {
    try {
      final targetDate =
          date ??
          DateTime.parse((await widget.operationDateService.current()).value);
      final existing = await const LocalActivityRepository().findByDate(
        targetDate,
      );
      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ActivityEntryPage(initialData: existing, targetDate: targetDate),
        ),
      );
      if (mounted) _refreshActivityEntry();
    } catch (_) {
      if (!mounted) return;
      _showMessage('Operation Dateを取得できませんでした。');
    }
  }

  Future<void> _showPastDraftsOnce() async {
    if (_draftNoticeShown || !AppRepositoryRegistry.hasContainer) return;
    _draftNoticeShown = true;

    try {
      final operationDate = DateTime.parse(
        (await widget.operationDateService.current()).value,
      );
      final drafts =
          (await AppRepositoryRegistry.container.activityDrafts.findAll())
              .where(
                (draft) =>
                    DateTime.parse(draft.localDate).isBefore(operationDate),
              )
              .toList();
      if (drafts.isEmpty || !mounted) return;

      final items = <ActivityDraftRecoveryItem>[];
      for (final draft in drafts) {
        final date = DateTime.parse(draft.localDate);
        items.add(
          ActivityDraftRecoveryItem(
            draft: draft,
            hasFormalRecord:
                await const LocalActivityRepository().findByDate(date) != null,
            isDailyLogConfirmed: await DailyLogMutationGuard.isDateConfirmed(
              date,
            ),
          ),
        );
      }
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ActivityDraftRecoveryDialog(
          items: items,
          onResume: (draft) => _openEntry(DateTime.parse(draft.localDate)),
          onFinalize: _finalizePastDraft,
          onDiscard: _discardPastDraft,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('未確定Activityデータを読み込めませんでした');
    }
  }

  Future<String?> _finalizePastDraft(ActivityDraft draft) async {
    final date = DateTime.parse(draft.localDate);
    try {
      if (await DailyLogMutationGuard.isDateConfirmed(date)) {
        return '${draft.localDate}のDaily Logは確定済みです。訂正処理を開始してください。';
      }
      if (await const LocalActivityRepository().findByDate(date) != null) {
        return '${draft.localDate}には正式Activity Recordがあります。Draftから上書きできません。';
      }
      await ActivityDraftFinalizeService(
        AppRepositoryRegistry.container.database,
      ).finalize(draft: draft);
      return null;
    } on ConfirmedDailyLogException {
      return '${draft.localDate}のDaily Logは確定済みです。訂正処理を開始してください。';
    } on RepositoryException catch (error) {
      final cause = error.cause;
      if (cause is FormatException) {
        return '${draft.localDate}の${cause.message}';
      }
      return '${draft.localDate}のActivity記録を確定できませんでした';
    } catch (_) {
      return '${draft.localDate}のActivity記録を確定できませんでした';
    }
  }

  Future<String?> _discardPastDraft(ActivityDraft draft) async {
    try {
      PersistenceAccess.requireWrite('activityDraft.discard');
      final repository = AppRepositoryRegistry.container.activityDrafts;
      await repository.deleteById(draft.id);
      if (await repository.findById(draft.id) != null) {
        throw StateError('ACTIVITY Draft was not deleted.');
      }
      return null;
    } catch (_) {
      return '${draft.localDate}の未確定データを破棄できませんでした';
    }
  }

  void _showMessage(String message) {
    showBaseCampOperationNotice(
      context,
      title: 'ACTIVITY DRAFT',
      message: message,
      result: BaseCampOperationNoticeResult.information,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return _buildBaseCampEntry(context);
    }
    final viewPadding = MediaQuery.paddingOf(context);
    return AmbientPageScaffold(
      appBar: operationAppBar(
        context,
        centerTitle: true,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        forceMaterialTransparency: true,
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const ActivityMechanicalBackButton())
            : null,
        title: PresentationCapabilities.staticAppBarOf(context)
            ? const Text('ACTIVITY')
            : const ActivityMechanicalCounterTitle(),
      ),
      ambient: (_) => const ActivityAmbientBackground(),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          viewPadding.top + kToolbarHeight + AppSpacing.lg,
          AppSpacing.lg,
          viewPadding.bottom + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              icon: Icons.directions_walk_outlined,
              title: 'ACTIVITY ENTRY',
            ),

            AppSpacing.gapSM,

            const OperationDescription(
              text:
                  '本日の歩数・排便など\n'
                  '本日の活動を記録します。',
            ),

            AppSpacing.gapMD,

            FutureBuilder<bool>(
              future: _activityExists,
              builder: (context, snapshot) {
                final activityExists = snapshot.data ?? false;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ActivityGlassAction(
                      child: OperationButton(
                        key: const ValueKey('activity-entry-button'),
                        icon: Icons.edit_outlined,
                        text: 'ACTIVITY ENTRY',
                        transparentSurface: true,
                        frostedGradient: true,
                        reportUnavailableTap:
                            !appInitializationController.value.isReadOnly &&
                            snapshot.connectionState == ConnectionState.done &&
                            !snapshot.hasError &&
                            activityExists,
                        onPressed:
                            appInitializationController.value.isReadOnly ||
                                snapshot.connectionState !=
                                    ConnectionState.done ||
                                snapshot.hasError ||
                                activityExists
                            ? null
                            : _openEntry,
                      ),
                    ),
                    if (activityExists) ...[
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text:
                            '本日のACTIVITYは登録済みです。\n'
                            '編集する場合はRECORDから行ってください。',
                      ),
                    ],
                  ],
                );
              },
            ),

            AppSpacing.gapXL,

            const SectionHeader(icon: Icons.history, title: 'RECORD'),

            AppSpacing.gapSM,

            const OperationDescription(
              text:
                  '過去の活動履歴を\n'
                  '確認・編集できます。',
            ),

            AppSpacing.gapMD,

            _ActivityGlassAction(
              child: OperationButton(
                icon: Icons.history_outlined,
                text: 'RECORD',
                transparentSurface: true,
                frostedGradient: true,
                onPressed: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ActivityHistoryPage(),
                    ),
                  );
                  if (mounted) _refreshActivityEntry();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseCampEntry(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff171d17),
    appBar: AppBar(
      centerTitle: true,
      title: const Text('ACTIVITY'),
      backgroundColor: const Color(0xff242e25),
      foregroundColor: const Color(0xffe9dfc5),
    ),
    body: SafeArea(
      bottom: true,
      minimum: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, viewport) {
          final headerWidth = viewport.maxWidth;
          final facilityHeight = (headerWidth - 34) * 9 / 16;
          final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final decorativeScale = ((1.5 - textScale) / 0.5)
              .clamp(0.0, 1.0)
              .toDouble();
          final compactSpacing = 1 - decorativeScale;
          final availableBinderHeight =
              viewport.maxHeight - facilityHeight - 43;
          final leadingSpace = availableBinderHeight >= 430
              ? 20 * decorativeScale
              : 0.0;
          return Padding(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.asset(
                      baseCampActivityEntryAsset,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                Container(
                  color: const Color(0xff314d39),
                  padding: const EdgeInsets.all(5),
                  child: const Text(
                    'BASE CAMP / FIELD OPERATIONS',
                    style: TextStyle(color: Color(0xffe7dfc2), fontSize: 11),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ActivityClipboard(
                    leadingSpace: leadingSpace,
                    topPadding: textScale >= 1.4 ? 28 : 32,
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        colorScheme: Theme.of(context).colorScheme.copyWith(
                          primary: ActivityClipboard.green,
                          onPrimary: const Color(0xfff3ead4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FutureBuilder<
                            ({
                              DateTime date,
                              int? steps,
                              bool activityExists,
                              bool dailyLogLocked,
                              bool dailyLogConfirmed,
                            })
                          >(
                            future: _clipboardSummary,
                            builder: (context, snapshot) {
                              final date = snapshot.data?.date;
                              if (date == null) {
                                return Text(
                                  snapshot.hasError
                                      ? '記録を取得できませんでした'
                                      : '日付を取得中',
                                );
                              }
                              final steps = snapshot.data?.steps;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}  /  TODAY',
                                    style: const TextStyle(
                                      color: ActivityClipboard.ink,
                                    ),
                                  ),
                                  Text(
                                    steps == null ? '未確定' : '$steps 歩',
                                    style: const TextStyle(
                                      color: ActivityClipboard.ink,
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Text(
                                    'OFFICIAL STEPS',
                                    style: TextStyle(
                                      color: ActivityClipboard.ink,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          SizedBox(
                            height: textScale >= 1.4
                                ? 2
                                : 16 - (8 * compactSpacing),
                          ),
                          FutureBuilder<
                            ({
                              DateTime date,
                              int? steps,
                              bool activityExists,
                              bool dailyLogLocked,
                              bool dailyLogConfirmed,
                            })
                          >(
                            future: _clipboardSummary,
                            builder: (context, snapshot) {
                              final activityRecorded =
                                  snapshot.data?.activityExists == true;
                              final finalized =
                                  activityRecorded ||
                                  snapshot.data?.dailyLogConfirmed == true;
                              final unavailable =
                                  snapshot.connectionState !=
                                      ConnectionState.done ||
                                  snapshot.hasError;
                              return ActivityPaperNote(
                                key: const ValueKey('activity-entry-button'),
                                label: 'ACTIVITY ENTRY',
                                caption: '01 / INPUT',
                                description: activityRecorded
                                    ? '本日のACTIVITYは確定済み'
                                    : finalized
                                    ? '本日の記録は確定済み'
                                    : '歩数・排便を記入',
                                color: finalized
                                    ? const Color(0xffa3a79b)
                                    : const Color(0xffaebd91),
                                completed: finalized,
                                onPressed:
                                    !appInitializationController
                                            .value
                                            .isReadOnly &&
                                        !unavailable &&
                                        snapshot.data?.activityExists ==
                                            false &&
                                        snapshot.data?.dailyLogLocked == false
                                    ? _openEntry
                                    : null,
                              );
                            },
                          ),
                          SizedBox(
                            height: textScale >= 1.4
                                ? 2
                                : 13 - (5 * compactSpacing),
                          ),
                          ActivityPaperNote(
                            label: 'ACTIVITY RECORD',
                            caption: '02 / ARCHIVE',
                            description: '保存済みの記録を確認・編集',
                            color: const Color(0xffe3d5aa),
                            onPressed: () async {
                              await Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ActivityHistoryPage(),
                                ),
                              );
                              if (mounted) _refreshActivityEntry();
                            },
                          ),
                          SizedBox(
                            height: textScale >= 1.4
                                ? 2
                                : 16 - (8 * compactSpacing),
                          ),
                          const Divider(color: Color(0xff879378), height: 1),
                          SizedBox(
                            height: textScale >= 1.4
                                ? 2
                                : 10 - (6 * compactSpacing),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 3),
                              child: SizedBox(
                                width: 222,
                                child: ActivityPaperNote(
                                  label: 'DATA CENTER',
                                  caption: 'EXTERNAL / 03',
                                  external: true,
                                  color: const Color(0xffb9c5b5),
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.dataCenterHistory,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Preserves Activity's action geometry while the child button applies the
/// operation-only left-to-right frosted material.
class _ActivityGlassAction extends StatelessWidget {
  const _ActivityGlassAction({required this.child});

  final OperationButton child;

  @override
  Widget build(BuildContext context) => child;
}
