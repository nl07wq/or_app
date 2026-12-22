import 'package:flutter/material.dart';

import '../themes/base_camp/widgets/base_camp_save_terminal.dart';

import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/base_camp_retro_terminal.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/activity_data.dart';
import '../../core/models/bowel_movement_record.dart';
import '../../core/models/digestive_event.dart';
import '../../core/models/morning_data.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/repositories/morning_repository.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/services/persistence_access.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/confirmed_log_message.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/ambient_page_scaffold.dart';
import '../../core/widgets/dashboard_glass_card.dart';
import '../../core/widgets/operation_description.dart';
import '../../core/widgets/operation_text_field.dart';
import '../../core/widgets/section_header.dart';
import '../food/widgets/food_input_fields.dart';
import '../food/widgets/food_saved_floating_hud.dart';
import '../repositories/app_repository_container.dart';
import '../operation_date/services/operation_date_service.dart';
import 'models/activity_draft.dart';
import 'models/activity_summary_state.dart';
import 'repository/activity_repository.dart';
import 'services/activity_draft_finalize_service.dart';
import 'services/bowel_movement_resolver.dart';
import 'widgets/bowel_card.dart';
import 'widgets/digestive_event_card.dart';
import 'widgets/activity_mechanical_back_button.dart';
import 'widgets/activity_ambient_kinetic_field.dart';
import 'widgets/activity_mechanical_counter_title.dart';
import 'widgets/activity_clipboard.dart';

enum _EditableStepField { measuredSteps, carryOver }

enum _EntryMode { loading, locked, draft, formal, error }

class ActivityEntryPage extends StatefulWidget {
  final ActivityData? initialData;
  final DateTime? targetDate;
  final bool returnAfterSave;

  const ActivityEntryPage({
    super.key,
    this.initialData,
    this.targetDate,
    this.returnAfterSave = false,
  });

  @override
  State<ActivityEntryPage> createState() => _ActivityEntryPageState();
}

class _ActivityEntryPageState extends State<ActivityEntryPage> {
  late DateTime _date;
  late final TextEditingController _measuredStepsController;
  late final TextEditingController _carryOverController;
  late final FocusNode _measuredStepsFocusNode;
  late final FocusNode _carryOverFocusNode;
  late final TextEditingController _bowelAmountController;
  late final TextEditingController _bowelShapeController;
  int _previousCarryOverDeduction = 0;
  _EditableStepField _lastFocusedField = _EditableStepField.measuredSteps;
  _EntryMode _mode = _EntryMode.loading;
  ActivityData? _formalData;
  ActivityDraft? _draft;
  List<ActivityDraftDigestiveEvent> _digestiveEvents = [];
  Object? _loadError;
  bool _hasDraftConflict = false;
  bool _isBusy = false;
  int _eventIdSuffix = 0;
  DateTime? _operationDate;

  bool get _isFormal => _mode == _EntryMode.formal;

  bool get _isToday =>
      _operationDate != null && _isSameDate(_date, _operationDate!);

  bool get _usesDigestiveEvents =>
      !_isFormal || _formalData?.digestiveEvents != null;

  @override
  void initState() {
    super.initState();
    _date = widget.initialData?.date ?? widget.targetDate ?? DateTime(1970);
    _measuredStepsController = TextEditingController();
    _carryOverController = TextEditingController(text: '0');
    _measuredStepsFocusNode = FocusNode();
    _carryOverFocusNode = FocusNode();
    _bowelAmountController = TextEditingController();
    _bowelShapeController = TextEditingController();
    _measuredStepsFocusNode.addListener(
      () => _updateFocusedField(
        _measuredStepsFocusNode,
        _EditableStepField.measuredSteps,
      ),
    );
    _carryOverFocusNode.addListener(
      () => _updateFocusedField(
        _carryOverFocusNode,
        _EditableStepField.carryOver,
      ),
    );
    _initializeDateContext();
  }

  Future<void> _initializeDateContext() async {
    final suppliedDate = widget.initialData?.date ?? widget.targetDate;
    if (suppliedDate != null && !AppRepositoryRegistry.hasContainer) {
      _date = suppliedDate;
      await _initializeForDate(
        suppliedDate,
        suppliedRecord: widget.initialData,
      );
      return;
    }
    try {
      final operationDate = DateTime.parse(
        (await const OperationDateService().current()).value,
      );
      final targetDate = suppliedDate ?? operationDate;
      if (!mounted) return;
      _operationDate = operationDate;
      _date = targetDate;
      await _initializeForDate(targetDate, suppliedRecord: widget.initialData);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _mode = _EntryMode.error;
      });
    }
  }

  @override
  void dispose() {
    _measuredStepsController.dispose();
    _carryOverController.dispose();
    _measuredStepsFocusNode.dispose();
    _carryOverFocusNode.dispose();
    _bowelAmountController.dispose();
    _bowelShapeController.dispose();
    super.dispose();
  }

  Future<void> _initializeForDate(
    DateTime date, {
    ActivityData? suppliedRecord,
  }) async {
    if (mounted) {
      setState(() {
        _mode = _EntryMode.loading;
        _loadError = null;
        _hasDraftConflict = false;
      });
    }

    try {
      final confirmed = await DailyLogMutationGuard.isDateConfirmed(date);
      if (!mounted || !_isSameDate(_date, date)) return;
      if (confirmed) {
        setState(() => _mode = _EntryMode.locked);
        return;
      }

      final formal =
          suppliedRecord ??
          await const LocalActivityRepository().findByDate(date);
      ActivityDraft? draft;
      if (AppRepositoryRegistry.hasContainer) {
        draft = await AppRepositoryRegistry.container.activityDrafts.findByDate(
          date,
        );
      }
      if (!mounted || !_isSameDate(_date, date)) return;

      if (formal != null) {
        _applyFormalRecord(formal);
        setState(() {
          _formalData = formal;
          _draft = null;
          _hasDraftConflict = draft != null;
          _mode = _EntryMode.formal;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _loadLegacyBowel(date);
        });
      } else {
        _formalData = null;
        if (draft != null) {
          _applyDraft(draft);
        } else {
          _resetInput();
        }
        setState(() {
          _draft = draft;
          _mode = _EntryMode.draft;
        });
      }
      await _loadPreviousCarryOver(date);
    } catch (error) {
      if (!mounted || !_isSameDate(_date, date)) return;
      setState(() {
        _loadError = error;
        _mode = _EntryMode.error;
      });
    }
  }

  void _applyFormalRecord(ActivityData data) {
    _measuredStepsController.text = data.measuredSteps.toString();
    _carryOverController.text = data.carryOver.toString();
    final bowelMovement = data.bowelMovement;
    _bowelAmountController.text = switch (bowelMovement.status) {
      BowelMovementStatus.unconfirmed => '',
      BowelMovementStatus.none => '0',
      BowelMovementStatus.recorded => bowelMovement.amount?.toString() ?? '',
    };
    _bowelShapeController.text = _shapeControllerValue(bowelMovement.shape);
    _digestiveEvents = [
      for (final event in data.digestiveEvents ?? const <DigestiveEvent>[])
        ActivityDraftDigestiveEvent(
          id: event.id,
          sequence: event.sequence,
          amount: event.amount,
          shape: event.shape,
          relief: event.relief,
          recordedAt: event.recordedAt,
        ),
    ];
  }

  void _applyDraft(ActivityDraft draft) {
    _measuredStepsController.text = draft.measuredStepsInput;
    _carryOverController.text = draft.carryOverInput;
    _bowelAmountController.clear();
    _bowelShapeController.clear();
    _digestiveEvents = draft.digestiveEvents.isEmpty
        ? [_createDigestiveEvent(sequence: 1)]
        : draft.digestiveEvents.toList();
  }

  void _resetInput() {
    _measuredStepsController.clear();
    _carryOverController.text = '0';
    _bowelAmountController.clear();
    _bowelShapeController.clear();
    _digestiveEvents = [_createDigestiveEvent(sequence: 1)];
    _draft = null;
  }

  void _updateFocusedField(FocusNode node, _EditableStepField field) {
    if (node.hasFocus) _lastFocusedField = field;
  }

  Future<void> _loadPreviousCarryOver(DateTime date) async {
    final previous = await loadPreviousActivity(date);
    if (!mounted || !_isSameDate(_date, date)) return;
    setState(() {
      _previousCarryOverDeduction = previous?.carryOver ?? 0;
    });
  }

  int? get _measuredSteps => int.tryParse(_measuredStepsController.text.trim());

  int? get _carryOver {
    final text = _carryOverController.text.trim();
    return text.isEmpty ? 0 : int.tryParse(text);
  }

  int? get _officialSteps {
    final measuredSteps = _measuredSteps;
    final carryOver = _carryOver;
    if (measuredSteps == null || carryOver == null) return null;
    final officialSteps =
        measuredSteps + carryOver - _previousCarryOverDeduction;
    return officialSteps < 0 ? null : officialSteps;
  }

  bool _validateSteps() {
    final measuredSteps = _measuredSteps;
    final carryOver = _carryOver;
    if (measuredSteps == null ||
        measuredSteps < 0 ||
        carryOver == null ||
        carryOver < 0 ||
        _officialSteps == null) {
      _showActivitySaveFailure('正式歩数は0以上で入力してください');
      return false;
    }
    return true;
  }

  String? _digestiveValidationMessage() {
    if (_digestiveEvents.isEmpty ||
        _isEmptyDigestiveEvent(_digestiveEvents.first)) {
      return 'DIGESTIVE 1を入力してください\n'
          '排便がない場合は「なし」を選択してください';
    }
    for (final event in _digestiveEvents) {
      if (event.amount == null ||
          (event.amount == 0 &&
              (event.shape != null || event.relief != null)) ||
          (event.amount! > 0 &&
              (event.shape == null || event.relief == null))) {
        return 'DIGESTIVE ${event.sequence}の入力が不足しています\n'
            '排便がない場合はAmountを0として記録してください';
      }
      if (event.amount == 0) continue;
    }
    return null;
  }

  Future<void> _saveExisting() async {
    if (_isBusy || !_validateSteps()) return;
    final validationMessage = _usesDigestiveEvents
        ? _digestiveValidationMessage()
        : null;
    if (validationMessage != null) {
      _showActivitySaveFailure(validationMessage);
      return;
    }

    final save = BaseCampSaveOperation.begin(
      context,
      BaseCampSaveModule.activity,
    );
    setState(() => _isBusy = true);
    final initial = _formalData!;
    final bowelMovement = _usesDigestiveEvents
        ? initial.bowelMovement
        : _buildBowelMovement();
    final digestiveEvents = _usesDigestiveEvents
        ? _buildFormalDigestiveEvents()
        : initial.digestiveEvents;
    final updated = initial.copyWith(
      date: _date,
      measuredSteps: _measuredSteps!,
      carryOver: _carryOver!,
      stepsEntered: true,
      carryOverEntered: true,
      bowelMovement: bowelMovement,
      digestiveEvents: digestiveEvents,
      updatedAt: DateTime.now(),
    );

    try {
      await saveActivity(updated);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (mounted) {
        showConfirmedLogMessage(context, error);
        _showActivitySaveFailure(error.toString());
      }
      return;
    } on ArgumentError {
      save?.fail();
      _showActivitySaveFailure('正式歩数は0以上で入力してください');
      return;
    } catch (_) {
      save?.fail();
      if (mounted) _showActivitySaveFailure('ACTIVITYの保存に失敗しました');
      return;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }

    if (!mounted) return;
    ActionableFeedbackRegion.resolveDeferred(ActionableFeedbackResult.accepted);
    save?.complete();
    if (save == null) FoodSavedFloatingHud.showFor(context, label: 'ACTIVITY');
    if (widget.returnAfterSave) {
      Navigator.pop(context, true);
    } else {
      Navigator.popUntil(context, ModalRoute.withName(AppRoutes.activity));
    }
  }

  Future<void> _saveDraft() async {
    if (_isBusy) return;
    if (!AppRepositoryRegistry.hasContainer) {
      _showActivityDraftFailure('一時保存に失敗しました');
      return;
    }
    final save = BaseCampSaveOperation.begin(
      context,
      BaseCampSaveModule.activity,
    );
    setState(() => _isBusy = true);
    try {
      PersistenceAccess.requireWrite('activityDraft.save');
      await DailyLogMutationGuard.assertDateMutable(_date);
      final draft = _buildDraft();
      await AppRepositoryRegistry.container.activityDrafts.save(draft);
      save?.verifying();
      final stored = await AppRepositoryRegistry.container.activityDrafts
          .findByDate(_date);
      if (!mounted) return;
      setState(() => _draft = stored ?? draft);
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.accepted,
      );
      save?.complete();
      if (save == null) {
        FoodSavedFloatingHud.showFor(context, label: 'ACTIVITY DRAFT');
      }
    } catch (_) {
      save?.fail();
      if (mounted) _showActivityDraftFailure('一時保存に失敗しました');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _finalizeDraft() async {
    if (_isBusy || !_validateSteps()) return;
    final validationMessage = _digestiveValidationMessage();
    if (validationMessage != null) {
      _showActivitySaveFailure(validationMessage);
      return;
    }
    if (!AppRepositoryRegistry.hasContainer) {
      _showMessage('${_formatDate(_date)}のActivity記録を確定できませんでした');
      return;
    }

    final save = BaseCampSaveOperation.begin(
      context,
      BaseCampSaveModule.activity,
    );
    setState(() => _isBusy = true);
    try {
      PersistenceAccess.requireWrite('activityDraft.finalize');
      await DailyLogMutationGuard.assertDateMutable(_date);
      final repository = AppRepositoryRegistry.container.activityDrafts;
      await repository.save(_buildDraft());
      save?.verifying();
      final storedDraft = await repository.findByDate(_date);
      if (storedDraft == null) {
        throw StateError('Saved ACTIVITY Draft could not be reloaded.');
      }
      final saved = await ActivityDraftFinalizeService(
        AppRepositoryRegistry.container.database,
      ).finalize(draft: storedDraft);
      await refreshActivitySummary();
      if (!mounted) return;
      setState(() {
        _applyFormalRecord(saved);
        _formalData = saved;
        _draft = null;
        _mode = _EntryMode.formal;
      });
      _showMessage('${_formatDate(_date)}のActivity記録を確定しました');
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.accepted,
      );
      save?.complete();
      if (save == null) {
        FoodSavedFloatingHud.showFor(context, label: 'ACTIVITY');
      }
      Navigator.popUntil(context, ModalRoute.withName(AppRoutes.activity));
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (mounted) {
        showConfirmedLogMessage(context, error);
        _showActivitySaveFailure(error.toString());
      }
    } catch (_) {
      save?.fail();
      if (mounted) {
        _showActivitySaveFailure('${_formatDate(_date)}のActivity記録を確定できませんでした');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  ActivityDraft _buildDraft() {
    final now = DateTime.now().toUtc();
    return ActivityDraft(
      localDate: _formatDate(_date),
      measuredStepsInput: _measuredStepsController.text,
      carryOverInput: _carryOverController.text,
      digestiveEvents: _digestiveEvents.every(_isEmptyDigestiveEvent)
          ? const []
          : _digestiveEvents,
      createdAt: _draft?.createdAt ?? now,
      updatedAt: now,
    );
  }

  List<DigestiveEvent> _buildFormalDigestiveEvents() {
    return DigestiveEvent.normalizeAndValidate([
      for (final event in _digestiveEvents)
        if (!_isEmptyDigestiveEvent(event))
          DigestiveEvent(
            id: event.id,
            sequence: event.sequence,
            amount: event.amount!,
            shape: event.shape,
            relief: event.relief,
            recordedAt: event.recordedAt,
          ),
    ]);
  }

  Future<void> _pickDate() async {
    if (_isFormal || _mode == _EntryMode.locked) return;
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: _date,
    );
    if (picked == null || _isSameDate(picked, _date)) return;
    _date = picked;
    _previousCarryOverDeduction = 0;
    await _initializeForDate(picked);
  }

  void _addQuickSteps(int amount) {
    final controller = _lastFocusedField == _EditableStepField.measuredSteps
        ? _measuredStepsController
        : _carryOverController;
    final focusNode = _lastFocusedField == _EditableStepField.measuredSteps
        ? _measuredStepsFocusNode
        : _carryOverFocusNode;
    final current = int.tryParse(controller.text.trim()) ?? 0;
    final text = (current + amount).toString();
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    focusNode.requestFocus();
    setState(() {});
  }

  void _adjustMeasuredSteps(int delta) {
    final current = _measuredSteps ?? 0;
    final text = (current + delta).clamp(0, 1 << 31).toString();
    _measuredStepsController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  void _adjustCarryOver(int delta) {
    final current = _carryOver ?? 0;
    final text = (current + delta).clamp(0, 1 << 31).toString();
    _carryOverController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  void _addDigestiveEvent() {
    setState(() {
      _digestiveEvents = [..._digestiveEvents, _createDigestiveEvent()];
    });
  }

  ActivityDraftDigestiveEvent _createDigestiveEvent({int? sequence}) {
    final now = DateTime.now();
    final id =
        'digestive:${_formatDate(_date)}:'
        '${now.microsecondsSinceEpoch}:${_eventIdSuffix++}';
    return ActivityDraftDigestiveEvent(
      id: id,
      sequence: sequence ?? _digestiveEvents.length + 1,
      recordedAt: now,
    );
  }

  static bool _isEmptyDigestiveEvent(ActivityDraftDigestiveEvent event) =>
      event.amount == null && event.shape == null && event.relief == null;

  void _updateDigestiveEvent(ActivityDraftDigestiveEvent updated) {
    setState(() {
      _digestiveEvents = [
        for (final event in _digestiveEvents)
          if (event.id == updated.id) updated else event,
      ];
    });
  }

  Future<void> _confirmDeleteDigestiveEvent(
    ActivityDraftDigestiveEvent event,
  ) async {
    final confirmed = await showBaseCampOperationConfirmation(
      context,
      title: 'DELETE DIGESTIVE EVENT',
      message: 'この排便イベントを削除しますか？',
      confirmLabel: '削除',
      cancelLabel: 'キャンセル',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      final remaining = _digestiveEvents
          .where((candidate) => candidate.id != event.id)
          .toList();
      _digestiveEvents = [
        for (var index = 0; index < remaining.length; index++)
          ActivityDraftDigestiveEvent(
            id: remaining[index].id,
            sequence: index + 1,
            amount: remaining[index].amount,
            shape: remaining[index].shape,
            relief: remaining[index].relief,
            recordedAt: remaining[index].recordedAt,
          ),
      ];
    });
  }

  BowelMovementRecord _buildBowelMovement() {
    final amountText = _bowelAmountController.text.trim();
    if (amountText.isEmpty) {
      final existing = _formalData?.bowelMovement;
      if (existing?.status == BowelMovementStatus.recorded &&
          existing?.amount == null) {
        return existing!;
      }
      return const BowelMovementRecord.unconfirmed();
    }
    final amount = int.tryParse(amountText);
    if (amount == null || amount == 0) {
      return const BowelMovementRecord.none();
    }
    final shape = int.tryParse(_bowelShapeController.text.trim()) ?? 1;
    return BowelMovementRecord.recorded(amount: amount, shape: shape + 1);
  }

  Future<void> _loadLegacyBowel(DateTime date) async {
    if (_usesDigestiveEvents ||
        (_formalData?.bowelMovement.isConfirmed ?? false)) {
      return;
    }
    final records = await MorningRepository.getAll();
    MorningData? legacyMorning;
    for (final record in records) {
      final recordDate = DateTime.parse(record.date);
      if (_isSameDate(recordDate, date)) {
        legacyMorning = record;
        break;
      }
    }
    final bowelMovement = const BowelMovementResolver().resolve(
      legacyMorning: legacyMorning,
    );
    if (!mounted ||
        !_isSameDate(_date, date) ||
        _bowelAmountController.text.isNotEmpty ||
        !bowelMovement.isConfirmed) {
      return;
    }
    setState(() {
      _bowelAmountController.text =
          bowelMovement.status == BowelMovementStatus.none
          ? '0'
          : bowelMovement.amount?.toString() ?? '';
      _bowelShapeController.text = _shapeControllerValue(bowelMovement.shape);
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showBaseCampOperationNotice(
      context,
      title: 'ACTIVITY',
      message: message,
      result: BaseCampOperationNoticeResult.information,
    );
  }

  void _showActivitySaveFailure(String detail) {
    if (!mounted) return;
    ActionableFeedbackRegion.resolveDeferred(
      ActionableFeedbackResult.unavailable,
    );
    FoodSavedFloatingHud.showFor(
      context,
      label: 'ACTIVITY',
      failed: true,
      detail: detail,
    );
  }

  void _showActivityDraftFailure(String detail) {
    if (!mounted) return;
    ActionableFeedbackRegion.resolveDeferred(
      ActionableFeedbackResult.unavailable,
    );
    FoodSavedFloatingHud.showFor(
      context,
      label: 'ACTIVITY DRAFT',
      failed: true,
      detail: detail,
    );
  }

  static String _shapeControllerValue(int? domainShape) {
    if (domainShape == null) return '';
    return (domainShape - 1).clamp(0, 2).toString();
  }

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.paddingOf(context);
    final baseCamp = BaseCampPresentation.isActive(context);
    final screen = BaseCampRetroTerminalScreen(
      screenKey: 'activity-entry',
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
              ? baseCampSaveTitle(
                  context,
                  BaseCampSaveModule.activity,
                  const Text('ACTIVITY ENTRY'),
                )
              : const ActivityMechanicalCounterTitle(
                  mode: ActivityMechanicalCounterMode.entry,
                ),
        ),
        ambient: (_) => baseCamp
            ? const SizedBox.shrink()
            : const ActivityAmbientBackground(),
        body: switch (_mode) {
          _EntryMode.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          _EntryMode.error => _LoadError(
            error: _loadError,
            onRetry: () =>
                _initializeForDate(_date, suppliedRecord: widget.initialData),
          ),
          _EntryMode.locked => _ConfirmedActivityLock(date: _date),
          _EntryMode.draft || _EntryMode.formal => _buildEntryBody(viewPadding),
        },
      ),
    );
    return baseCamp
        ? ColoredBox(color: const Color(0xff171d17), child: screen.child)
        : screen;
  }

  Widget _buildEntryBody(EdgeInsets viewPadding) {
    final officialSteps = _officialSteps;
    final baseCamp = BaseCampPresentation.isActive(context);
    final scrollView = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        baseCamp ? 17 : AppSpacing.cardPadding.left,
        baseCamp
            ? AppSpacing.cardPadding.top
            : viewPadding.top + kToolbarHeight + AppSpacing.cardPadding.top,
        baseCamp ? 17 : AppSpacing.cardPadding.right,
        viewPadding.bottom + AppSpacing.cardPadding.bottom,
      ),
      child: _entrySurface(
        baseCamp,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (baseCamp) ...[
              Text(
                _formatDate(_date),
                style: const TextStyle(
                  color: ActivityClipboard.ink,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                '歩数・排便の記録',
                style: TextStyle(
                  color: ActivityClipboard.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SectionHeader(
                    icon: Icons.directions_walk_outlined,
                    title: _isToday ? 'DAILY ACTIVITY' : 'PAST ACTIVITY',
                  ),
                ),
              ),
            if (!_isToday) ...[
              AppSpacing.gapSM,
              Semantics(
                label: '${_formatDate(_date)}のActivity入力',
                child: Text(
                  '${_formatDate(_date)} のActivity入力',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
            if (_hasDraftConflict) ...[
              AppSpacing.gapMD,
              const MaterialBanner(
                backgroundColor: Colors.transparent,
                content: Text('同じ日付の未確定Draftがあります。正式Recordを優先して表示しています。'),
                actions: [SizedBox.shrink()],
              ),
            ],
            AppSpacing.gapMD,
            DecoratedBox(
              decoration: BaseCampPresentation.isActive(context)
                  ? BoxDecoration(
                      color: const Color(0xffe1dfc5),
                      border: Border.all(color: const Color(0xff879378)),
                      borderRadius: BorderRadius.circular(4),
                    )
                  : DashboardGlassCard.decoration(
                      Theme.of(context).colorScheme,
                    ),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  title: baseCamp
                      ? const Text(
                          'Date',
                          style: TextStyle(color: ActivityClipboard.ink),
                        )
                      : const Text('Date'),
                  trailing: baseCamp
                      ? Text(
                          _formatDate(_date),
                          style: const TextStyle(color: ActivityClipboard.ink),
                        )
                      : Text(_formatDate(_date)),
                  onTap: _isFormal ? null : _pickDate,
                ).inputFeedback(),
              ),
            ),
            AppSpacing.gapMD,
            _MeasuredStepsField(
              controller: _measuredStepsController,
              focusNode: _measuredStepsFocusNode,
              enabled: !_isBusy,
              onChanged: (_) => setState(() {}),
              onIncrement: () => _adjustMeasuredSteps(1),
              onDecrement: () => _adjustMeasuredSteps(-1),
            ),
            AppSpacing.gapMD,
            _MeasuredStepsField(
              controller: _carryOverController,
              focusNode: _carryOverFocusNode,
              label: 'Carry Over',
              onChanged: (_) => setState(() {}),
              enabled: !_isBusy,
              incrementKey: const ValueKey('activity-carry-over-increment'),
              incrementTooltip: 'Increase Carry Over by 1',
              onIncrement: () => _adjustCarryOver(1),
              decrementKey: const ValueKey('activity-carry-over-decrement'),
              decrementTooltip: 'Decrease Carry Over by 1',
              onDecrement: () => _adjustCarryOver(-1),
            ),
            AppSpacing.gapMD,
            _ReadOnlyStepDisplay(
              label: 'Previous day Carry Over deduction',
              value: _previousCarryOverDeduction,
              prefix: '-',
            ),
            AppSpacing.gapMD,
            if (baseCamp)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: ActivityClipboard.green,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'OFFICIAL STEPS  ${officialSteps == null ? '未計測' : _formatSteps(officialSteps)}',
                  style: const TextStyle(
                    color: Color(0xfff1e8d0),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else
              _OfficialStepsDisplay(officialSteps: officialSteps),
            AppSpacing.gapMD,
            if (baseCamp)
              LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final value in const [
                      10,
                      50,
                      100,
                      500,
                      1000,
                      2500,
                      5000,
                      10000,
                    ])
                      SizedBox(
                        width: (constraints.maxWidth - 12) / 4,
                        child: OutlinedButton(
                          key: ValueKey('activity-quick-steps-$value'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.all(2),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () => _addQuickSteps(value),
                          child: Text('+$value', textAlign: TextAlign.center),
                        ),
                      ),
                  ],
                ),
              )
            else
              Column(
                children: [
                  _QuickStepRow(
                    values: const [10, 50, 100, 500, 1000],
                    enabled: !_isBusy,
                    onPressed: _addQuickSteps,
                  ),
                  const SizedBox(height: 8),
                  _QuickStepRow(
                    values: const [2500, 5000, 7500, 10000],
                    enabled: !_isBusy,
                    onPressed: _addQuickSteps,
                  ),
                ],
              ),
            AppSpacing.gapLG,
            if (_usesDigestiveEvents)
              _buildDigestiveEvents()
            else
              BowelCard(
                amountController: _bowelAmountController,
                shapeController: _bowelShapeController,
              ),
            AppSpacing.gapLG,
            if (_isFormal)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ActivitySaveButton(
                    text: 'SAVE ACTIVITY',
                    onPressed: _isBusy ? null : _saveExisting,
                  ),
                  AppSpacing.gapSM,
                  _saveDescription('Activity記録を更新', baseCamp),
                ],
              )
            else ...[
              Semantics(
                label: '入力途中の内容を一時保存',
                button: true,
                child: _ActivitySaveButton(
                  icon: Icons.save_outlined,
                  text: 'SAVE DRAFT',
                  onPressed: _isBusy ? null : _saveDraft,
                ),
              ),
              AppSpacing.gapSM,
              _saveDescription('入力途中の内容を一時保存', baseCamp),
              AppSpacing.gapMD,
              Semantics(
                label: '${_formatDate(_date)}のActivity記録を確定',
                button: true,
                child: _ActivitySaveButton(
                  text: 'SAVE ACTIVITY',
                  onPressed: _isBusy ? null : _finalizeDraft,
                ),
              ),
              AppSpacing.gapSM,
              _saveDescription(
                _isToday ? '本日のActivity記録を確定' : 'この日のActivity記録を確定',
                baseCamp,
              ),
            ],
          ],
        ),
      ),
    );
    if (!baseCamp) return scrollView;
    return Padding(
      padding: EdgeInsets.only(top: viewPadding.top + kToolbarHeight),
      child: scrollView,
    );
  }

  Widget _saveDescription(String text, bool baseCamp) => baseCamp
      ? Text(
          text,
          style: const TextStyle(color: ActivityClipboard.ink, height: 1.6),
        )
      : OperationDescription(text: text);

  Widget _entrySurface(bool baseCamp, {required Widget child}) => baseCamp
      ? ActivityClipboard(
          child: Theme(
            data: Theme.of(context).copyWith(
              textTheme: Theme.of(context).textTheme.apply(
                bodyColor: ActivityClipboard.ink,
                displayColor: ActivityClipboard.ink,
              ),
              colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: ActivityClipboard.green,
                onPrimary: const Color(0xfff3ead4),
                primaryContainer: ActivityClipboard.green,
                onPrimaryContainer: const Color(0xfff3ead4),
                surface: const Color(0xffe9dfc5),
                onSurface: ActivityClipboard.ink,
              ),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: ActivityClipboard.ink),
              child: child,
            ),
          ),
        )
      : DashboardGlassCard(child: child);

  Widget _buildDigestiveEvents() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ActivitySectionHeader(
          icon: Icons.monitor_heart,
          title: 'DIGESTIVE',
        ),
        if (_digestiveEvents.isEmpty) ...[
          AppSpacing.gapMD,
          Semantics(
            label: '排便記録なし',
            child: Text(
              'DIGESTIVE 1 未入力',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
        for (final event in _digestiveEvents) ...[
          AppSpacing.gapMD,
          DigestiveEventCard(
            event: event,
            enabled: !_isBusy,
            onChanged: _updateDigestiveEvent,
            onDelete: () => _confirmDeleteDigestiveEvent(event),
          ),
        ],
        AppSpacing.gapMD,
        Semantics(
          label: '排便記録を追加',
          button: true,
          child: BaseCampTerminalPaletteScope.maybeOf(context) == null
              ? OutlinedButton.icon(
                  key: const ValueKey('add-digestive-event'),
                  onPressed: _isBusy ? null : _addDigestiveEvent,
                  icon: const Icon(Icons.add),
                  label: const Text('ADD DIGESTIVE'),
                ).actionableFeedback()
              : BaseCampTerminalMechanicalKey(
                  key: const ValueKey('add-digestive-event'),
                  height: 48,
                  onPressed: _isBusy ? null : _addDigestiveEvent,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.add),
                      SizedBox(width: 6),
                      Text('ADD DIGESTIVE'),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  static bool _isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

class _ConfirmedActivityLock extends StatelessWidget {
  final DateTime date;

  const _ConfirmedActivityLock({required this.date});

  @override
  Widget build(BuildContext context) {
    final localDate =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    return Center(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: DashboardGlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 36),
              AppSpacing.gapMD,
              const Text(
                'この日のログは確定済みです。\n変更する場合は訂正処理を開始してください。',
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapSM,
              Text(localDate),
              AppSpacing.gapMD,
              OperationButton(
                text: 'BACK TO DASHBOARD',
                icon: Icons.arrow_back,
                frostedGradient: true,
                onPressed: () => Navigator.popUntil(
                  context,
                  ModalRoute.withName(AppRoutes.dashboard),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;

  const _LoadError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Activity入力データを読み込めませんでした'),
            AppSpacing.gapSM,
            Text(
              error?.toString() ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            AppSpacing.gapMD,
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('RETRY'),
            ).actionableFeedback(),
          ],
        ),
      ),
    );
  }
}

class _MeasuredStepsField extends StatelessWidget {
  const _MeasuredStepsField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onIncrement,
    required this.onDecrement,
    this.label = 'Measured steps',
    this.incrementKey = const ValueKey('activity-measured-steps-increment'),
    this.incrementTooltip = 'Increase measured steps by 1',
    this.decrementKey = const ValueKey('activity-measured-steps-decrement'),
    this.decrementTooltip = 'Decrease measured steps by 1',
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final String label;
  final Key incrementKey;
  final String incrementTooltip;
  final Key decrementKey;
  final String decrementTooltip;

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: ActivityClipboard.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  onChanged: onChanged,
                  style: const TextStyle(
                    color: ActivityClipboard.ink,
                    fontSize: 20,
                  ),
                  decoration: const InputDecoration(
                    filled: true,
                    fillColor: Color(0xfff0e8d1),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: decrementKey,
                tooltip: decrementTooltip,
                onPressed: enabled ? onDecrement : null,
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                key: incrementKey,
                tooltip: incrementTooltip,
                onPressed: enabled ? onIncrement : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      );
    }
    final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: baseCamp
              ? _ActivityNumericLcd(
                  id: label == 'Measured steps' ? 'measured' : 'carry-over',
                  label: label,
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    keyboardType: TextInputType.number,
                    onChanged: onChanged,
                    maxLines: 1,
                    style: _activityLcdValueStyle(context),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ).inputFeedback(),
                )
              : OperationTextField(
                  controller: controller,
                  focusNode: focusNode,
                  label: label,
                  keyboardType: TextInputType.number,
                  onChanged: onChanged,
                  glass: true,
                ),
        ),
        const SizedBox(width: AppSpacing.xs),
        SizedBox(
          height: baseCamp ? _ActivityNumericLcd.height : 56,
          child: !baseCamp
              ? FoodNumericStepper(
                  fillParent: true,
                  incrementKey: incrementKey,
                  incrementTooltip: incrementTooltip,
                  onIncrement: enabled ? onIncrement : null,
                  decrementKey: decrementKey,
                  decrementTooltip: decrementTooltip,
                  onDecrement: enabled ? onDecrement : null,
                )
              : _ActivityStepKeys(
                  incrementKey: incrementKey,
                  incrementTooltip: incrementTooltip,
                  onIncrement: enabled ? onIncrement : null,
                  decrementKey: decrementKey,
                  decrementTooltip: decrementTooltip,
                  onDecrement: enabled ? onDecrement : null,
                ),
        ),
      ],
    );
  }
}

class _QuickStepRow extends StatelessWidget {
  const _QuickStepRow({
    required this.values,
    required this.enabled,
    required this.onPressed,
  });

  final List<int> values;
  final bool enabled;
  final ValueChanged<int> onPressed;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var index = 0; index < values.length; index++) ...[
        if (index > 0) const SizedBox(width: 6),
        Expanded(
          child: BaseCampTerminalPaletteScope.maybeOf(context) == null
              ? OutlinedButton(
                  key: ValueKey('activity-quick-steps-${values[index]}'),
                  onPressed: enabled ? () => onPressed(values[index]) : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: .18),
                    side: BorderSide(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: .18),
                    ),
                  ),
                  child: FittedBox(child: Text('+${values[index]}')),
                ).actionableFeedback()
              : BaseCampTerminalMechanicalKey(
                  key: ValueKey('activity-quick-steps-${values[index]}'),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  onPressed: enabled ? () => onPressed(values[index]) : null,
                  child: Text(
                    '+${values[index]}',
                    maxLines: 1,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(fontSize: 8),
                  ),
                ),
        ),
      ],
    ],
  );
}

class _ReadOnlyStepDisplay extends StatelessWidget {
  final String label;
  final int value;
  final String prefix;

  const _ReadOnlyStepDisplay({
    required this.label,
    required this.value,
    required this.prefix,
  });

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xffe1dfc5),
          border: Border.all(color: const Color(0xff879378)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: ActivityClipboard.ink)),
            Text(
              '$prefix${_formatSteps(value)} steps',
              style: const TextStyle(
                color: ActivityClipboard.ink,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return _ActivityNumericLcd(
        id: 'carry-over-deduction',
        label: label,
        child: Text(
          '$prefix${_formatSteps(value)} steps',
          maxLines: 1,
          style: _activityLcdValueStyle(context),
        ),
      );
    }
    return BaseCampTerminalDisplay(
      child: InputDecorator(
        decoration: _activityGlassInputDecoration(context, label),
        child: Text('$prefix${_formatSteps(value)} steps'),
      ),
    );
  }
}

class _OfficialStepsDisplay extends StatelessWidget {
  final int? officialSteps;

  const _OfficialStepsDisplay({required this.officialSteps});

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return _ActivityNumericLcd(
        id: 'official',
        label: 'Official steps',
        child: Text(
          officialSteps == null
              ? '--'
              : '${_formatSteps(officialSteps!)} steps',
          maxLines: 1,
          style: _activityLcdValueStyle(context),
        ),
      );
    }
    return BaseCampTerminalDisplay(
      child: InputDecorator(
        decoration: _activityGlassInputDecoration(context, 'Official steps'),
        child: Text(
          officialSteps == null
              ? '--'
              : '${_formatSteps(officialSteps!)} steps',
        ),
      ),
    );
  }
}

class _ActivitySectionHeader extends StatelessWidget {
  const _ActivitySectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return Text(
        title,
        style: const TextStyle(
          color: ActivityClipboard.ink,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      );
    }
    final header = SectionHeader(icon: icon, title: title);
    if (BaseCampTerminalPaletteScope.maybeOf(context) == null) return header;
    return BaseCampTerminalSectionHeader(indicator: false, child: header);
  }
}

class _ActivityNumericLcd extends StatelessWidget {
  const _ActivityNumericLcd({
    required this.id,
    required this.label,
    required this.child,
  });

  static const double height = 72;
  static const Color _surface = Color(0xffb9c8a0);
  static const Color _dark = Color(0xff263c29);
  static const Color _secondary = Color(0xff526c4b);
  static const Color _recessedFrame = Color(0xff4d6148);
  static const Color _outerBorder = Color(0xff263a29);

  final String id;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final negative = BaseCampTerminalPaletteScope.of(context).negative;
    final surface = negative ? _dark : _surface;
    final foreground = negative ? _surface : _dark;
    final secondary = negative ? const Color(0xff9aab86) : _secondary;
    return SizedBox(
      key: ValueKey<String>('activity-lcd-$id'),
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _recessedFrame,
          border: Border.all(color: _outerBorder, width: 2),
          borderRadius: BorderRadius.circular(5),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x990b0f09),
              blurRadius: 2,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ColoredBox(
                  key: ValueKey<String>('activity-lcd-surface-$id'),
                  color: surface,
                ),
                IgnorePointer(
                  child: CustomPaint(
                    key: ValueKey<String>('activity-lcd-grid-$id'),
                    painter: _ActivityLcdGridPainter(color: foreground),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: foreground),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          label,
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.visible,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: secondary,
                                fontSize: 9,
                                height: 1.15,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: child,
                          ),
                        ),
                      ],
                    ),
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

TextStyle? _activityLcdValueStyle(BuildContext context) {
  final negative = BaseCampTerminalPaletteScope.of(context).negative;
  return Theme.of(context).textTheme.titleMedium?.copyWith(
    color: negative ? const Color(0xffb9c8a0) : const Color(0xff263c29),
    fontSize: 15,
    height: 1,
  );
}

class _ActivityLcdGridPainter extends CustomPainter {
  const _ActivityLcdGridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .08)
      ..strokeWidth = 1;
    for (var x = 0.5; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.5; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_ActivityLcdGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ActivityStepKeys extends StatelessWidget {
  const _ActivityStepKeys({
    required this.incrementKey,
    required this.incrementTooltip,
    required this.onIncrement,
    required this.decrementKey,
    required this.decrementTooltip,
    required this.onDecrement,
  });

  final Key incrementKey;
  final String incrementTooltip;
  final VoidCallback? onIncrement;
  final Key decrementKey;
  final String decrementTooltip;
  final VoidCallback? onDecrement;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: FoodNumericStepper.width,
    child: Column(
      children: <Widget>[
        Expanded(
          child: Tooltip(
            message: incrementTooltip,
            child: BaseCampTerminalMechanicalKey(
              key: incrementKey,
              onPressed: onIncrement,
              padding: EdgeInsets.zero,
              child: const Icon(Icons.keyboard_arrow_up, size: 18),
            ),
          ),
        ),
        Expanded(
          child: Tooltip(
            message: decrementTooltip,
            child: BaseCampTerminalMechanicalKey(
              key: decrementKey,
              onPressed: onDecrement,
              padding: EdgeInsets.zero,
              child: const Icon(Icons.keyboard_arrow_down, size: 18),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ActivitySaveButton extends StatelessWidget {
  const _ActivitySaveButton({
    required this.text,
    required this.onPressed,
    this.icon,
  });

  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon ?? Icons.save_outlined),
        label: Text(text),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      );
    }
    if (BaseCampTerminalPaletteScope.maybeOf(context) == null) {
      return OperationButton(
        text: text,
        icon: icon,
        frostedGradient: true,
        deferFeedback: true,
        onPressed: onPressed,
      );
    }
    return BaseCampTerminalMechanicalKey(
      height: 52,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
          Text(text, maxLines: 1),
        ],
      ),
    );
  }
}

InputDecoration _activityGlassInputDecoration(
  BuildContext context,
  String label,
) {
  final scheme = Theme.of(context).colorScheme;
  final classicTerminal = BaseCampPresentation.isActive(context);
  return InputDecoration(
    labelText: label,
    filled: true,
    fillColor: classicTerminal
        ? scheme.surfaceContainer
        : scheme.surface.withValues(alpha: .22),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(classicTerminal ? 4 : 4),
      borderSide: BorderSide(
        color: classicTerminal
            ? scheme.outline
            : scheme.primary.withValues(alpha: .18),
      ),
    ),
  );
}

String _formatSteps(int steps) => steps.toString().replaceAllMapped(
  RegExp(r'(?<!^)(?=(\d{3})+$)'),
  (_) => ',',
);
