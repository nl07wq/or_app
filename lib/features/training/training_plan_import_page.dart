import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/models/training_set_v2.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/global_touch_ripple.dart';
import '../report_sync/widgets/report_sync_action_bar.dart';
import 'models/training_plan_proposal.dart';
import 'services/training_plan_service.dart';
import 'services/training_plan_reference_data.dart';
import 'training_entry_page.dart';
import 'widgets/training_dot_matrix_title.dart';
import 'widgets/training_led_back_button.dart';
import 'widgets/training_kinetic_scaffold.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';
import 'widgets/training_plan_chalkboard.dart';

class TrainingPlanImportPage extends StatefulWidget {
  const TrainingPlanImportPage({super.key, this.sourceRecordId, this.service});

  final String? sourceRecordId;
  final TrainingPlanService? service;

  @override
  State<TrainingPlanImportPage> createState() => _TrainingPlanImportPageState();
}

class _TrainingPlanImportPageState extends State<TrainingPlanImportPage> {
  final _response = TextEditingController();
  late final TrainingPlanService _service;
  late final Future<TrainingPlanReferenceData> _references;
  Future<Map<String, Object?>>? _summary;
  TrainingMethod _method = TrainingMethod.fullBody;
  TrainingSplitSession _session = TrainingSplitSession.a;
  TrainingReferenceMode _mode = TrainingReferenceMode.auto;
  TrainingBestType _best = TrainingBestType.maxWeight;
  int _count = 3;
  final _order = <String>[];
  final _categories = <String, TrainingPlanCategory>{};
  TrainingPlanPreview? _preview;
  bool _busy = false;
  bool _selectionChanged = false;
  String? _error;
  String? _selectedReferenceId;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? TrainingPlanService();
    _selectedReferenceId = widget.sourceRecordId;
    if (_selectedReferenceId != null) {
      _mode = TrainingReferenceMode.specificSession;
    }
    _references = _service.referenceData().then((data) {
      if (!mounted) return data;
      if (_mode == TrainingReferenceMode.specificSession &&
          !data.eligibleRecords.any(
            (r) => r.id == _selectedReferenceId && r.strengthTrainingPerformed,
          )) {
        _error = 'REFERENCE SESSIONを利用できません';
      }
      return data;
    });
  }

  @override
  void dispose() {
    _response.dispose();
    super.dispose();
  }

  TrainingPlanSelection? _selection(TrainingPlanReferenceData data) {
    if (_mode == TrainingReferenceMode.specificSession &&
        !data.eligibleRecords.any(
          (record) =>
              record.id == _selectedReferenceId &&
              record.strengthTrainingPerformed,
        )) {
      return null;
    }
    if (_order.isEmpty ||
        _order.any((id) => id.isEmpty) ||
        (_method != TrainingMethod.custom &&
            _order.length != data.choices(_method, _session).length)) {
      return null;
    }
    return TrainingPlanSelection(
      method: _method,
      session: _session,
      referenceMode: _mode,
      recordId: _mode == TrainingReferenceMode.specificSession
          ? _selectedReferenceId
          : null,
      bestType: _best,
      referenceCount: _count,
      exerciseOrder: _order,
      categories: _method == TrainingMethod.twoSplit ? _categories : const {},
    );
  }

  Future<void> _copy(TrainingPlanSelection selection) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prompt = await _service.prepareSelection(selection);
      await Clipboard.setData(ClipboardData(text: prompt));
      if (!mounted) return;
      showBaseCampOperationNotice(
        context,
        title: 'TRAINING PLAN',
        message: 'TRAINING PLAN PROMPTをコピーしました',
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _validate(TrainingPlanSelection? selection) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
    });
    try {
      final preview = await _service.preview(
        _response.text,
        expectedSelection: selection,
        requireSelection: _selectionChanged,
      );
      if (!mounted) return;
      setState(() => _preview = preview);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _paste() async {
    if (_busy) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    setState(() {
      _response.text = data!.text!;
      _preview = null;
      _error = null;
    });
  }

  void _clear() {
    if (_busy) return;
    setState(() {
      _response.clear();
      _preview = null;
      _error = null;
    });
  }

  void _change(TrainingPlanReferenceData data, VoidCallback change) {
    setState(() {
      change();
      _selectionChanged = true;
      _preview = null;
      _error = null;
      final selection = _selection(data);
      _summary = selection == null ? null : _service.describe(selection);
    });
  }

  Widget _dropdown<T>(
    String label,
    T? value,
    List<T> items,
    String Function(T) text,
    ValueChanged<T> changed,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: DropdownButtonFormField<T>(
      key: ValueKey((label, value)),
      initialValue: items.contains(value) ? value : null,
      isExpanded: true,
      itemHeight: null,
      style: const TextStyle(
        fontFamily: 'MPlus1Code',
        fontSize: 14,
        height: 1.5,
        color: TrainingPlanChalkboard.chalk,
      ),
      decoration: InputDecoration(
        labelText: label,
        isDense: false,
        contentPadding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: const TextStyle(color: TrainingPlanChalkboard.chalk),
        floatingLabelStyle: const TextStyle(
          color: TrainingPlanChalkboard.chalk,
        ),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: Color(0xff788971)),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: Color(0xffd9e8bf), width: 2),
        ),
        disabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: Color(0xff526052)),
        ),
      ),
      dropdownColor: TrainingPlanChalkboard.surface,
      selectedItemBuilder: (context) => [
        for (final item in items)
          Text(text(item), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
      items: [
        for (final item in items)
          DropdownMenuItem(
            value: item,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(text(item), softWrap: true),
            ),
          ),
      ],
      onChanged: _busy
          ? null
          : (item) {
              if (item != null) changed(item);
            },
    ).inputFeedback(),
  );

  List<Widget> _selectionControls(TrainingPlanReferenceData data) {
    final groups = data.choices(_method, _session, categories: _categories);
    final sessions = data.eligibleRecords
        .where((r) => r.strengthTrainingPerformed)
        .toList();
    return [
      _dropdown(
        'TRAINING METHOD',
        _method,
        TrainingMethod.values,
        (v) => const ['FULL BODY', '2-SPLIT', 'CUSTOM'][v.index],
        (v) => _change(data, () {
          _method = v;
          _order.clear();
        }),
      ),
      if (_method == TrainingMethod.twoSplit)
        _dropdown(
          'SESSION',
          _session,
          TrainingSplitSession.values,
          (v) => v == TrainingSplitSession.a ? '胸・肩' : '背中・脚',
          (v) => _change(data, () {
            _session = v;
            _order.clear();
          }),
        ),
      if (_method == TrainingMethod.custom) ...[
        _dropdown<String>(
          'ADD EXERCISE',
          null,
          groups.single
              .where((v) => !_order.contains(v.key))
              .map((v) => v.key)
              .toList(),
          (v) => groups.single.firstWhere((c) => c.key == v).label,
          (v) => _change(data, () => _order.add(v)),
        ),
        for (final (i, key) in _order.indexed)
          ListTile(
            title: Text(groups.single.firstWhere((c) => c.key == key).label),
            leading: i == 0
                ? null
                : IconButton(
                    tooltip: 'Move exercise up',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: _busy
                        ? null
                        : () => _change(data, () {
                            _order.removeAt(i);
                            _order.insert(i - 1, key);
                          }),
                  ),
            trailing: IconButton(
              tooltip: 'Remove exercise',
              icon: const Icon(Icons.close),
              onPressed: _busy
                  ? null
                  : () => _change(data, () => _order.removeAt(i)),
            ),
          ),
      ] else ...[
        if (_method == TrainingMethod.twoSplit)
          for (final choice in data.unclassifiedChoices)
            _dropdown<TrainingPlanCategory>(
              '部位を指定 — ${choice.label}',
              _categories[choice.key],
              TrainingPlanCategory.values,
              (value) => value.label,
              (value) => _change(data, () {
                _categories[choice.key] = value;
                _order.clear();
              }),
            ),
        for (final (i, group) in groups.indexed)
          _dropdown<String>(
            'EXERCISE ${i + 1}',
            i < _order.length && _order[i].isNotEmpty ? _order[i] : null,
            group.map((v) => v.key).toList(),
            (v) => group.firstWhere((c) => c.key == v).label,
            (v) => _change(data, () {
              while (_order.length <= i) {
                _order.add('');
              }
              _order[i] = v;
            }),
          ),
      ],
      _dropdown(
        'REFERENCE DATA',
        _mode,
        TrainingReferenceMode.values,
        (v) => const [
          'AUTO — LATEST STRENGTH',
          'SPECIFIC SESSION',
          'PERSONAL BEST',
          'RECENT AVERAGE',
        ][v.index],
        (v) => _change(data, () => _mode = v),
      ),
      if (_mode == TrainingReferenceMode.specificSession)
        _dropdown(
          'REFERENCE SESSION',
          _selectedReferenceId,
          sessions.map((r) => r.id).toList(),
          (id) {
            final r = sessions.firstWhere((e) => e.id == id);
            return '${r.localDate} — ${r.displaySessionName ?? r.v2Data?.exercises.firstOrNull?.exerciseName ?? r.v1Data?.exercises.firstOrNull?.exerciseName ?? ''}';
          },
          (v) => _change(data, () => _selectedReferenceId = v),
        ),
      if (_mode == TrainingReferenceMode.personalBest)
        _dropdown(
          'BEST TYPE',
          _best,
          TrainingBestType.values,
          (v) => const ['MAX WEIGHT', 'EST. 1RM', 'MAX VOLUME'][v.index],
          (v) => _change(data, () => _best = v),
        ),
      if (_mode == TrainingReferenceMode.recentAverage)
        _dropdown(
          'REFERENCE COUNT',
          _count,
          const [3, 5, 10],
          (v) => '$v',
          (v) => _change(data, () => _count = v),
        ),
    ];
  }

  Future<void> _apply() async {
    final preview = _preview;
    if (preview == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.apply(preview);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const TrainingEntryPage()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TrainingKineticScaffold(
    appBar: operationAppBar(
      context,
      centerTitle: true,
      backgroundColor: const Color(0xff303a31),
      foregroundColor: TrainingPlanChalkboard.chalk,
      forceMaterialTransparency: false,
      elevation: 0,
      flexibleSpace: const Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 5,
          width: double.infinity,
          child: ColoredBox(color: Color(0xff8e7451)),
        ),
      ),
      leading: Navigator.canPop(context)
          ? (PresentationCapabilities.staticAppBarOf(context)
                ? const ClassicBackButton()
                : const TrainingLedBackButton())
          : null,
      title: PresentationCapabilities.staticAppBarOf(context)
          ? const Text('TRAINING PLAN')
          : const TrainingDotMatrixTitle(title: 'TRAINING PLAN'),
    ),
    body: FutureBuilder<TrainingPlanReferenceData>(
      future: _references,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Padding(
            padding: AppSpacing.cardPadding,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('REFERENCE SESSIONを利用できません: ${snapshot.error}'),
                  ],
                ),
              ),
            ),
          );
        }
        final data = snapshot.data!;
        final selection = _selection(data);
        return ColoredBox(
          color: TrainingPlanChalkboard.background,
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.dark(
                primary: Color(0xffc4d4ab),
                onPrimary: TrainingPlanChalkboard.background,
                surface: TrainingPlanChalkboard.surface,
                onSurface: TrainingPlanChalkboard.chalk,
                error: Color(0xffffb5a6),
              ),
              textTheme: Theme.of(context).textTheme.apply(
                fontFamily: 'MPlus1Code',
                bodyColor: TrainingPlanChalkboard.chalk,
                displayColor: TrainingPlanChalkboard.chalk,
              ),
            ),
            child: ListView(
              padding: AppSpacing.cardPadding,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TrainingPlanChalkboard(
                      title: 'PLAN PROMPT',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ..._selectionControls(data),
                          AppSpacing.gapSM,
                          const Divider(color: Color(0xff788971)),
                          Text(
                            'REFERENCE SUMMARY',
                            style: TrainingPlanChalkboard.heading,
                          ),
                          if (_mode == TrainingReferenceMode.specificSession &&
                              _selectedReferenceId != null &&
                              !data.eligibleRecords.any(
                                (record) =>
                                    record.id == _selectedReferenceId &&
                                    record.strengthTrainingPerformed,
                              ))
                            OperationButton(
                              icon: Icons.refresh_outlined,
                              text: 'USE AUTO REFERENCE',
                              onPressed: _busy
                                  ? null
                                  : () => _change(data, () {
                                      _mode = TrainingReferenceMode.auto;
                                      _selectedReferenceId = null;
                                    }),
                            ),
                          if (_order.isEmpty &&
                              (_mode == TrainingReferenceMode.auto ||
                                  _mode ==
                                      TrainingReferenceMode.specificSession))
                            Builder(
                              builder: (context) {
                                final record = data.eligibleRecords
                                    .where(
                                      (r) =>
                                          r.strengthTrainingPerformed &&
                                          (_mode ==
                                                  TrainingReferenceMode.auto ||
                                              r.id == _selectedReferenceId),
                                    )
                                    .firstOrNull;
                                return Text(
                                  record == null
                                      ? 'STRENGTH REFERENCE  UNAVAILABLE'
                                      : 'REFERENCE  ${record.localDate}',
                                );
                              },
                            ),
                          if (selection == null)
                            const Text(
                              'Complete the exercise and reference selection.',
                            )
                          else
                            FutureBuilder<Map<String, Object?>>(
                              future: _summary,
                              builder: (context, summary) {
                                if (summary.hasError) {
                                  return Text('${summary.error}');
                                }
                                final facts = summary.data;
                                if (facts == null) {
                                  return const Text('Loading references…');
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final entry
                                        in facts['exerciseReferences']! as List)
                                      Text(
                                        '${entry['exerciseName']} — ${(entry['equipment'] as Map?)?['name'] ?? 'なし'}\n'
                                        '${entry['referenceMode']} · ${(entry['referenceDates'] as List).join(' / ')}\n'
                                        'ID ${(entry['sourceRecordIds'] as List).join(' / ')} · '
                                        'v${(entry['recordFormats'] as List).join(' / ')} · '
                                        'REQUESTED ${entry['requested']} / AVAILABLE ${entry['available']}'
                                        '${entry['available'] == 0 ? ' · UNAVAILABLE' : ''}'
                                        '${(entry['recordFormats'] as List).contains(1) ? ' · 旧形式の実施記録（セット種別不明）' : ''}'
                                        '${_estimateSummary(Map<String, Object?>.from(entry as Map))}',
                                      ),
                                  ],
                                );
                              },
                            ),
                          AppSpacing.gapMD,
                          Text('OPERATION DATE  ${data.operationDate}'),
                          AppSpacing.gapMD,
                        ],
                      ),
                    ),
                    AppSpacing.gapMD,
                    OperationButton(
                      icon: Icons.content_copy_outlined,
                      text: 'COPY CHATGPT PROMPT',
                      onPressed: _busy || selection == null
                          ? null
                          : () => _copy(selection),
                    ),
                    AppSpacing.gapMD,
                    TrainingPlanChalkboard(
                      title: 'IMPORT PLAN',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _response,
                            style: const TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontFamilyFallback: ['MPlus1Code'],
                              color: TrainingPlanChalkboard.chalk,
                            ),
                            minLines: 8,
                            maxLines: 16,
                            decoration: const InputDecoration(
                              labelText: 'RESPONSE JSON',
                              border: OutlineInputBorder(),
                            ),
                          ).inputFeedback(),
                          AppSpacing.gapMD,
                          ReportSyncActionBar(
                            enabled: !_busy,
                            onPaste: _paste,
                            onClear: _clear,
                            onValidate: () => _validate(selection),
                          ),
                        ],
                      ),
                    ),
                    if (_preview != null) ...[
                      AppSpacing.gapXL,
                      if (_preview!.plan.planType == TrainingPlanType.rest) ...[
                        Text(
                          'PLAN READY',
                          style: TrainingPlanChalkboard.heading,
                        ),
                        AppSpacing.gapMD,
                        _RestPlanCard(preview: _preview!),
                      ] else ...[
                        TrainingPlanChalkboard(
                          title: 'PLAN READY',
                          child: Text(
                            'TRAINING PLAN',
                            style: TrainingPlanChalkboard.heading,
                          ),
                        ),
                        AppSpacing.gapMD,
                        for (final exercise in _preview!.plan.exercises) ...[
                          _PlanExerciseCard(exercise: exercise),
                          AppSpacing.gapMD,
                        ],
                        OperationCard(
                          child: OperationButton(
                            icon: Icons.playlist_add_check_outlined,
                            text: 'APPLY PLAN',
                            onPressed: _busy ? null : _apply,
                          ),
                        ),
                      ],
                    ],
                    if (_error != null) ...[
                      AppSpacing.gapMD,
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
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

String _estimateSummary(Map<String, Object?> reference) {
  if (reference.containsKey('estimatedOneRepMax')) {
    final estimate = reference['estimatedOneRepMax'] as Map?;
    final kg = estimate?['estimatedKg'] as num?;
    return kg == null
        ? '\nEST. 1RM — UNAVAILABLE'
        : '\nEST. 1RM ${kg.toStringAsFixed(1)} kg (Epley)';
  }
  final statistics = reference['derivedStatistics'] as Map?;
  if (statistics == null) return '';
  final kg = statistics['estimatedOneRepMaxKg'] as num?;
  final count = statistics['estimatedOneRepMaxSampleCount'];
  return '\nEST. 1RM ${kg == null ? 'UNAVAILABLE' : '${kg.toStringAsFixed(1)} kg'}'
      ' · SAMPLES $count (Epley)';
}

class _PlanExerciseCard extends StatelessWidget {
  const _PlanExerciseCard({required this.exercise});

  final TrainingPlanExercise exercise;

  @override
  Widget build(BuildContext context) => TrainingPlanChalkboard(
    title: exercise.name,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (exercise.equipment != null)
          Text('EQUIPMENT  ${exercise.equipment!.name}'),
        for (final type in const [TrainingSetType.warmUp, TrainingSetType.main])
          if (exercise.sets.any((set) => set.setType == type)) ...[
            AppSpacing.gapMD,
            Text(
              type == TrainingSetType.warmUp ? 'WARM-UP' : 'MAIN',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            AppSpacing.gapXS,
            for (final set in exercise.sets.where((set) => set.setType == type))
              Text(
                '${_number(set.plannedWeightKg)}kg × '
                '${set.targetMinReps == set.targetMaxReps ? set.targetMinReps : '${set.targetMinReps}–${set.targetMaxReps}'}',
              ),
            for (final set in exercise.sets.where(
              (set) => set.setType == type && set.restAfterSeconds != null,
            ))
              Text('SET ${set.order} · REST ${set.restAfterSeconds}s'),
          ],
      ],
    ),
  );
}

class _RestPlanCard extends StatelessWidget {
  const _RestPlanCard({required this.preview});

  final TrainingPlanPreview preview;

  @override
  Widget build(BuildContext context) => TrainingPlanChalkboard(
    title: 'REST PLAN',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'REST / NO TRAINING',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        AppSpacing.gapSM,
        Text('OPERATION DATE  ${preview.plan.operationDate}'),
        AppSpacing.gapMD,
        Text(preview.plan.note!),
        AppSpacing.gapLG,
        OperationButton(
          icon: Icons.arrow_back_outlined,
          text: 'BACK TO TRAINING',
          onPressed: () => Navigator.maybePop(context),
        ),
      ],
    ),
  );
}

String _number(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(1);
