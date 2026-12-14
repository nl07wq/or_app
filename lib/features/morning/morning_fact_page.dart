import 'package:flutter/material.dart';

import '../themes/base_camp/widgets/base_camp_save_terminal.dart';

import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/base_camp_retro_terminal.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/work_type.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/widgets/confirmed_log_message.dart';
import '../../core/widgets/ambient_page_scaffold.dart';
import '../../core/widgets/operation_button.dart';
import '../operation_date/models/operation_local_date.dart';
import '../operation_date/services/operation_date_service.dart';
import '../repositories/app_repository_container.dart';
import '../command_center/pages/command_center_page.dart';
import '../command_center/widgets/brief_debrief_page.dart';
import '../report_sync/models/report_sync_envelope.dart';
import '../report_sync/pages/report_sync_exchange_page.dart';
import '../food/widgets/food_saved_floating_hud.dart';

import 'services/morning_fact_initializer.dart';
import 'services/morning_submit_service.dart';
import 'widgets/body_card.dart';
import 'widgets/base_camp_status_style.dart';
import 'widgets/foot_card.dart';
import 'widgets/memo_input_card.dart';
import 'widgets/morning_submit_button.dart';
import 'widgets/recovery_card.dart';
import 'widgets/status_crt_monitor_title.dart';
import 'widgets/status_crt_back_button.dart';
import 'widgets/work_card.dart';
import 'widgets/status_radial_spectrum_ambient.dart';

import '../../core/models/morning_data.dart';

typedef DailyBriefCreationPageBuilder = Widget Function(VoidCallback onApplied);

class MorningFactPage extends StatefulWidget {
  const MorningFactPage({
    super.key,
    this.data,
    this.operationDateService = const OperationDateService(),
    this.returnAfterSave = false,
    this.dailyBriefCreationPageBuilder,
  });

  final MorningData? data;
  final OperationDateService operationDateService;
  final bool returnAfterSave;
  final DailyBriefCreationPageBuilder? dailyBriefCreationPageBuilder;

  bool get isEdit => data != null;

  @override
  State<MorningFactPage> createState() => _MorningFactPageState();
}

class _MorningFactPageState extends State<MorningFactPage> {
  bool _initialValuesLoaded = false;
  bool _submitting = false;
  String? _operationLocalDate;
  String? _initialOperationLocalDate;
  Object? _operationDateError;
  int _scheduleRequest = 0;
  bool _workLoading = false;
  bool _workDateUnavailable = false;
  bool _scheduleUnresolved = false;
  bool _applyingWork = false;
  bool _manualWorkType = false;
  final _manualWorkTimes = <TextEditingController>{};
  final _lastWorkTimes = <TextEditingController, String>{};

  List<TextEditingController> get _workTimes => [
    workStartController,
    workEndController,
    workBreakController,
  ];

  @override
  void initState() {
    super.initState();

    if (widget.data != null) {
      final data = widget.data!;

      weightController.text = data.weight?.toString() ?? '';
      bodyFatController.text = data.weight == null
          ? ''
          : data.bodyFat?.toString() ?? '';
      weightUnmeasured = data.weight == null;

      sleepController.text = data.sleepHours == null
          ? ''
          : _formatTime(data.sleepHours!);
      sleepScoreController.text = data.sleepScore?.toString() ?? '';
      sleepTimeUnmeasured = data.sleepHours == null;
      selectedSleepType = data.sleepType;

      footPainController.text = data.footPain.toString();

      selectedWorkType = data.workType;

      workStartController.text = data.workStart;
      workEndController.text = data.workEnd;
      workBreakController.text = data.workBreak;

      memoController.text = data.memo;
      _initialValuesLoaded = true;
    } else {
      for (final controller in _workTimes) {
        _lastWorkTimes[controller] = controller.text;
        controller.addListener(_trackWorkEdits);
      }
      _initializeNewMorning();
    }
  }

  Future<void> _initializeNewMorning() async {
    try {
      final operationLocalDate =
          (await widget.operationDateService.current()).value;
      final values = await const MorningFactInitializer().initialize(
        beforeOrOnLocalDate: operationLocalDate,
      );
      if (!mounted) return;

      weightController.text = values.weight;
      bodyFatController.text = values.bodyFat;
      sleepController.text = values.sleep;
      sleepScoreController.text = values.sleepScore;
      setState(() {
        if (values.hasPreviousRecord) {
          weightUnmeasured = values.weight.isEmpty;
          if (weightUnmeasured) {
            bodyFatController.clear();
          }
          sleepTimeUnmeasured = values.sleep.isEmpty;
        }
        _initialOperationLocalDate = operationLocalDate;
        _initialValuesLoaded = true;
      });
      await _loadWorkForDate(operationLocalDate);
    } catch (error) {
      if (!mounted) return;
      setState(() => _operationDateError = error);
    }
  }

  void _trackWorkEdits() {
    for (final controller in _workTimes) {
      final value = controller.text;
      if (_lastWorkTimes[controller] == value) continue;
      _lastWorkTimes[controller] = value;
      if (!_applyingWork) _manualWorkTimes.add(controller);
    }
  }

  Future<void> _pickOperationDate() async {
    final current = _operationLocalDate;
    if (current == null || _submitting) return;
    final date = DateTime.parse(current);
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(date.year < 2020 ? date.year : 2020),
      lastDate: DateTime(date.year > 2100 ? date.year : 2100, 12, 31),
    );
    if (!mounted || picked == null) return;
    final selected = OperationLocalDate.fromDateTime(picked).value;
    if (selected != _operationLocalDate) await _loadWorkForDate(selected);
  }

  Future<void> _loadWorkForDate(String date) async {
    final request = ++_scheduleRequest;
    setState(() {
      _operationLocalDate = date;
      _workLoading = true;
      _workDateUnavailable = false;
      _scheduleUnresolved = false;
      _applyWork(null);
    });

    // A saved STATUS remains owned by the existing history/edit flow.
    try {
      if (AppRepositoryRegistry.hasContainer &&
          await AppRepositoryRegistry.container.status.findByLocalDate(date) !=
              null) {
        if (!mounted || request != _scheduleRequest) return;
        setState(() {
          _workDateUnavailable = true;
          _workLoading = false;
        });
        return;
      }
    } catch (_) {
      if (!mounted || request != _scheduleRequest) return;
      setState(() {
        _workDateUnavailable = true;
        _workLoading = false;
      });
      return;
    }

    ({WorkType type, String? start, String? end, String? rest})? work;
    try {
      work = await const MorningFactInitializer().scheduledWorkFor(date);
    } catch (_) {
      // Manual entry remains available if the optional schedule read fails.
    }
    if (!mounted || request != _scheduleRequest) return;
    setState(() {
      _applyWork(work);
      _scheduleUnresolved = work == null;
      _workLoading = false;
    });
  }

  void _applyWork(
    ({WorkType type, String? start, String? end, String? rest})? work,
  ) {
    if (!_manualWorkType) selectedWorkType = work?.type ?? WorkType.work;
    _applyingWork = true;
    final candidates = [work?.start, work?.end, work?.rest];
    final controllers = _workTimes;
    for (var i = 0; i < controllers.length; i++) {
      final controller = controllers[i];
      if (!_manualWorkTimes.contains(controller)) {
        final value = candidates[i] ?? '';
        if (controller.text != value) controller.text = value;
      }
    }
    _applyingWork = false;
  }

  // Controllers
  final weightController = TextEditingController();
  final bodyFatController = TextEditingController();

  final sleepController = TextEditingController();
  final sleepScoreController = TextEditingController();

  final footPainController = TextEditingController();

  final workStartController = TextEditingController();

  final workEndController = TextEditingController();

  final workBreakController = TextEditingController();

  final memoController = TextEditingController();

  WorkType selectedWorkType = WorkType.work;
  SleepType selectedSleepType = SleepType.sleep;
  bool weightUnmeasured = false;
  bool sleepTimeUnmeasured = false;
  String? _measuredWeight;
  String? _measuredBodyFat;
  String? _measuredSleepTime;
  String? _measuredSleepScore;

  String _formatTime(double hours) {
    final totalMinutes = (hours * 60).round();
    final hour = totalMinutes ~/ 60;
    final minute = totalMinutes % 60;
    return '$hour:${minute.toString().padLeft(2, '0')}';
  }

  void _showError(String message) {
    showDialog(
      context: context,
      builder: (dialogContext) => BaseCampPresentation.isActive(context)
          ? BaseCampOperationPanel(
              title: 'STATUS VALIDATION',
              state: BaseCampOperationPanelState.result,
              result: BaseCampOperationPanelResult.failure,
              message: message,
              actions: <Widget>[
                BaseCampOperationPanelButton(
                  label: 'OK',
                  primary: true,
                  onPressed: () => Navigator.pop(dialogContext),
                ),
              ],
            )
          : AlertDialog(
              title: const Text('入力エラー'),
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('OK'),
                ).actionableFeedback(),
              ],
            ),
    );
  }

  Future<bool> _confirmDailyBriefCreation() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => BaseCampPresentation.isActive(context)
            ? BaseCampOperationPanel(
                title: 'DAILY BRIEF',
                state: BaseCampOperationPanelState.confirmation,
                message: 'DAILY BRIEFを作成できます。\n今すぐ作成しますか？',
                actions: <Widget>[
                  BaseCampOperationPanelButton(
                    label: 'CANCEL',
                    onPressed: () => Navigator.pop(dialogContext, false),
                  ),
                  BaseCampOperationPanelButton(
                    label: 'CREATE',
                    primary: true,
                    onPressed: () => Navigator.pop(dialogContext, true),
                  ),
                ],
              )
            : AlertDialog(
                title: const Text('DAILY BRIEF'),
                content: const Text('DAILY BRIEFを作成できます。\n今すぐ作成しますか？'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('YES'),
                  ).actionableFeedback(),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('NO'),
                  ).actionableFeedback(),
                ],
              ),
      ) ??
      false;

  Future<void> _openDailyBriefCreation() async {
    var applied = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            widget.dailyBriefCreationPageBuilder?.call(() => applied = true) ??
            ReportSyncExchangePage(
              exchangeType: ReportSyncExchangeType.morningBrief,
              onApplied: () => applied = true,
            ),
      ),
    );
    if (!mounted) return;
    if (applied) {
      // STATUS is complete once its DAILY BRIEF is applied. Keep the named
      // Dashboard route as the Command Center's actual Navigator parent, so
      // both its HUD Back action and system/browser Back return there.
      // A non-Dashboard caller still retains its root route.
      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: AppRoutes.commandCenter),
          builder: (_) => const CommandCenterPage(
            initialSection: CommandCenterSection.briefDebrief,
            initialBriefDebriefTab: BriefDebriefTab.dailyBrief,
          ),
        ),
        (route) => route.settings.name == AppRoutes.dashboard || route.isFirst,
      );
      return;
    }
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(AppRoutes.dashboard, (_) => false);
  }

  void _markBodyUnmeasured() {
    _measuredWeight = weightController.text;
    _measuredBodyFat = bodyFatController.text;
    setState(() {
      weightController.clear();
      bodyFatController.clear();
      weightUnmeasured = true;
    });
  }

  void _restoreMeasuredBody() {
    setState(() {
      weightController.text = _measuredWeight ?? '';
      bodyFatController.text = _measuredBodyFat ?? '';
      weightUnmeasured = false;
    });
  }

  void _markSleepTimeUnmeasured() {
    _measuredSleepTime = sleepController.text;
    _measuredSleepScore = sleepScoreController.text;
    setState(() {
      sleepController.clear();
      sleepScoreController.clear();
      sleepTimeUnmeasured = true;
    });
  }

  void _restoreMeasuredSleepTime() {
    setState(() {
      sleepController.text = _measuredSleepTime ?? '';
      sleepScoreController.text = _measuredSleepScore ?? '';
      sleepTimeUnmeasured = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.paddingOf(context);
    final baseCamp = BaseCampPresentation.isActive(context);
    return BaseCampRetroTerminalScreen(
      screenKey: 'status-entry',
      child: AmbientPageScaffold(
        appBar: operationAppBar(
          context,
          centerTitle: true,
          backgroundColor: baseCamp ? null : Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          forceMaterialTransparency: !baseCamp,
          leading: Navigator.canPop(context)
              ? (PresentationCapabilities.staticAppBarOf(context)
                    ? const ClassicBackButton()
                    : const StatusCrtBackButton())
              : null,
          title: baseCamp || PresentationCapabilities.staticAppBarOf(context)
              ? baseCampSaveTitle(
                  context,
                  BaseCampSaveModule.status,
                  const Text('STATUS ENTRY'),
                )
              : const StatusCrtMonitorTitle(mode: StatusCrtMonitorMode.entry),
        ),
        ambient: (_) => baseCamp
            ? const SizedBox.shrink()
            : const StatusAmbientBackground(),
        body: _operationDateError != null
            ? const Center(child: Text('Operation Dateを取得できませんでした。'))
            : !_initialValuesLoaded
            ? const Center(child: CircularProgressIndicator())
            : BaseCampStatusEntrySurface(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.cardPadding.left,
                    viewPadding.top +
                        kToolbarHeight +
                        AppSpacing.cardPadding.top,
                    AppSpacing.cardPadding.right,
                    viewPadding.bottom + AppSpacing.cardPadding.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.isEdit && _operationLocalDate != null) ...[
                        OperationButton(
                          key: const ValueKey('status-operation-date'),
                          icon: Icons.calendar_today_outlined,
                          text: _operationLocalDate!,
                          onPressed: _submitting ? null : _pickOperationDate,
                        ),
                        if (_workDateUnavailable)
                          const Text(
                            'この日のSTATUSは新規登録できません。登録済みの記録はRECORDから編集してください。',
                          ),
                        if (_scheduleUnresolved)
                          const Text(
                            'SCHEDULEの勤務予定を確認できませんでした。勤務情報を手動で入力してください。',
                            key: ValueKey('status-schedule-unresolved'),
                          ),
                        AppSpacing.gapMD,
                      ],
                      BodyCard(
                        weightController: weightController,
                        bodyFatController: bodyFatController,
                        weightUnmeasured: weightUnmeasured,
                        onWeightUnmeasured: _markBodyUnmeasured,
                        onWeightMeasured: _restoreMeasuredBody,
                        initiallyExpanded: !widget.isEdit,
                      ),

                      AppSpacing.gapMD,

                      RecoveryCard(
                        sleepController: sleepController,
                        sleepScoreController: sleepScoreController,
                        sleepType: selectedSleepType,
                        sleepTimeUnmeasured: sleepTimeUnmeasured,
                        onSleepTimeUnmeasured: _markSleepTimeUnmeasured,
                        onSleepTimeMeasured: _restoreMeasuredSleepTime,
                        initiallyExpanded: !widget.isEdit,
                        onSleepTypeChanged: (value) {
                          setState(() {
                            selectedSleepType = value;
                            if (value == SleepType.nap) {
                              sleepScoreController.clear();
                            }
                          });
                        },
                      ),

                      AppSpacing.gapMD,

                      FootCard(
                        controller: footPainController,
                        initiallyExpanded: !widget.isEdit,
                      ),

                      AppSpacing.gapMD,

                      WorkCard(
                        workType: selectedWorkType,
                        onChanged: (value) {
                          setState(() {
                            _manualWorkType = true;
                            selectedWorkType = value;
                          });
                        },
                        startController: workStartController,
                        endController: workEndController,
                        breakController: workBreakController,
                        initiallyExpanded: !widget.isEdit,
                      ),

                      AppSpacing.gapMD,

                      MemoInputCard(controller: memoController),

                      AppSpacing.gapXL,

                      MorningSubmitButton(
                        isEdit: widget.isEdit,
                        onPressed: _workLoading || _workDateUnavailable
                            ? null
                            : () async {
                                if (_submitting) return;
                                setState(() => _submitting = true);
                                final save = BaseCampSaveOperation.begin(
                                  context,
                                  BaseCampSaveModule.status,
                                );
                                String? error;
                                try {
                                  error = await MorningSubmitService.submit(
                                    onVerifying: save?.verifying,
                                    existingData: widget.data,
                                    workType: selectedWorkType,
                                    weightText: weightController.text,
                                    bodyFatText: bodyFatController.text,
                                    sleepText: sleepController.text,
                                    sleepScoreText: sleepScoreController.text,
                                    sleepType: selectedSleepType,
                                    footPainText: footPainController.text,
                                    workStart: workStartController.text,
                                    workEnd: workEndController.text,
                                    workBreak: workBreakController.text,
                                    memo: memoController.text,
                                    operationLocalDate: _operationLocalDate,
                                  );

                                  if (!context.mounted) return;

                                  if (error != null) {
                                    save?.fail();
                                    if (mounted) {
                                      setState(() => _submitting = false);
                                    }
                                    _showError(error);
                                    return;
                                  }

                                  // Use the established bottom confirmation surface for
                                  // both a new STATUS record and a verified update. The
                                  // messenger survives the following route hand-off.
                                  save?.complete();
                                  if (save == null) {
                                    FoodSavedFloatingHud.showFor(
                                      context,
                                      label: 'STATUS',
                                      successLabel: widget.isEdit
                                          ? 'UPDATED'
                                          : 'SAVED',
                                    );
                                  }

                                  if (!widget.isEdit &&
                                      _operationLocalDate ==
                                          _initialOperationLocalDate &&
                                      await _confirmDailyBriefCreation()) {
                                    if (!context.mounted) return;
                                    await _openDailyBriefCreation();
                                    return;
                                  }

                                  if (!context.mounted) return;

                                  if (widget.returnAfterSave) {
                                    Navigator.pop(context, true);
                                  } else {
                                    Navigator.of(
                                      context,
                                    ).pushNamedAndRemoveUntil(
                                      AppRoutes.dashboard,
                                      (route) => false,
                                    );
                                  }
                                } on ConfirmedDailyLogException catch (
                                  exception
                                ) {
                                  save?.fail();
                                  if (context.mounted) {
                                    setState(() => _submitting = false);
                                    showConfirmedLogMessage(context, exception);
                                  }
                                  return;
                                } catch (_) {
                                  save?.fail();
                                  if (context.mounted) {
                                    setState(() => _submitting = false);
                                    _showError('Operation Dateを取得できませんでした。');
                                  }
                                  return;
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    weightController.dispose();
    bodyFatController.dispose();

    sleepController.dispose();
    sleepScoreController.dispose();

    footPainController.dispose();

    workStartController.dispose();
    workEndController.dispose();
    workBreakController.dispose();

    memoController.dispose();

    super.dispose();
  }
}
