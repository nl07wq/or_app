import '../../../core/engine/activity_summary.dart';
import '../../../core/engine/food_summary.dart';
import '../../../core/engine/operation_engine.dart';
import '../../../core/engine/training_summary.dart';
import '../../../core/services/system_diagnostics.dart';
import '../../../core/services/work_calculator.dart';
import '../../../core/models/morning_data.dart';
import '../../morning/models/morning_fact.dart';
import '../../status/repositories/status_repository.dart';
import '../../training/models/training_record_read_model.dart';
import '../../training/repository/training_session_repository.dart';
import '../../training/services/training_energy_service.dart';
import '../models/dynamic_daily_target.dart';

class DynamicDailyTargetService {
  const DynamicDailyTargetService({
    required this.statusRepository,
    required this.trainingRepository,
  });

  final StatusRepository statusRepository;
  final TrainingSessionRepository trainingRepository;

  /// Keep the current day's work facts separate from body reference history.
  Future<DynamicDailyTargetResult> loadForOperationDate({
    required String operationDate,
    required FoodSummary? food,
    required ActivitySummary activity,
    required TrainingSummary? training,
    String trigger = 'date_bound_target',
  }) async {
    final statusRecords = await statusRepository.findAllCanonical();
    final history = statusRecords.values;
    final current = statusRecords.records
        .where((record) => record.localDate == operationDate)
        .firstOrNull
        ?.data;
    final workHours = current == null
        ? (statusRecords.hasIssues ? null : 0.0)
        : WorkCalculator.canonicalNetHours(current);
    final records = await trainingRepository.findRecordsByLocalDate(
      operationDate,
    );
    final energy = TrainingEnergyService.summarize(
      preferredRecords: records,
      localDate: operationDate,
    );
    final exercise = energy.trainingEstimatedCaloriesKcal;
    final result = DynamicDailyTargetEngine.evaluate(
      operationDate: operationDate,
      statusHistory: history,
      currentStatus: null,
      formalWorkHours: workHours,
      currentFormalStatus: current,
      useFormalSources: true,
      currentCaloriesKcal: food == null || food.mealCount == 0
          ? null
          : food.calories,
      currentProteinG: food == null || food.mealCount == 0
          ? null
          : food.protein,
      currentFatG: food == null || food.mealCount == 0 ? null : food.fat,
      currentCarbohydrateG: food == null || food.mealCount == 0
          ? null
          : food.carbohydrates,
      currentWaterMl: food?.waterRecorded == true ? food!.hydrationMl : null,
      formalTrainingRecorded: records.isNotEmpty,
      formalCardioAtLeast30Minutes: records.any(_hasThirtyMinuteCardio),
      trainingEnergyKcal: exercise,
      trainingEnergyStatus: energy.status,
    );
    final duration = current == null
        ? null
        : WorkCalculator.workDuration(
            start: current.workStart,
            end: current.workEnd,
            workBreak: current.workBreak,
          );
    final target = DynamicDailyTargetPresentation.caloriesTargetKcal(
      result.calories,
    );
    final weight = result.referenceBody.weight;
    SystemDiagnostics.instance.record(
      'DAILY_TARGET',
      'CALORIE_TARGET_RESOLVED',
      fields: {
        'release': const String.fromEnvironment(
          'OR_APP_RELEASE_COMMIT',
          defaultValue: 'local',
        ),
        'operationDate': operationDate,
        'contract': result.ruleVersion,
        'trigger': trigger,
        'statusAvailable': current != null,
        'statusReadIssues': statusRecords.hasIssues,
        'workType': current?.workType.name,
        'grossWorkMinutes': duration?.grossMinutes,
        'breakMinutes': duration?.breakMinutes,
        'canonicalNetWorkMinutes': result.recordedWorkMinutes,
        'weightSource': weight.sourceType.name,
        'weightSourceDate': weight.sourceLocalDate,
        'weightSampleCount': weight.sampleCount,
        'referenceWeightKg': weight.value,
        'baseWeightKcal': result.weightBurnKcal,
        'workKcal': result.workBurnKcal,
        'exerciseKcal': exercise,
        'exerciseStatus': energy.status.name,
        'baseBurnKcal': result.estimatedBaseBurnKcal,
        'totalBurnKcal': result.estimatedTotalBurnKcal,
        'calculatedTargetKcal': target,
        'effectiveTargetKcal': target,
        'reason': current == null
            ? 'no_same_day_status'
            : workHours == null
            ? 'invalid_work_data'
            : weight.sourceType.name,
      },
    );
    return result;
  }

  Future<DynamicDailyTargetResult> load({
    required String operationDate,
    required MorningFact? currentStatus,
    required FoodSummary? food,
    required ActivitySummary activity,
    required TrainingSummary? training,
  }) => loadForOperationDate(
    operationDate: operationDate,
    food: food,
    activity: activity,
    training: training,
  );

  static bool _hasThirtyMinuteCardio(TrainingRecordReadModel record) {
    final legacy = record.v1Data;
    if (legacy != null) {
      return legacy.cardioEntries.any((entry) => entry.durationMinutes >= 30);
    }
    return record.v2Data!.cardioEntries.any(
      (entry) => entry.durationSeconds >= 30 * 60,
    );
  }
}

abstract final class DynamicDailyTargetEngine {
  static DynamicDailyTargetResult evaluate({
    required String operationDate,
    required Iterable<MorningData> statusHistory,
    required MorningFact? currentStatus,
    required double? currentCaloriesKcal,
    required double? currentProteinG,
    required double? currentFatG,
    required double? currentCarbohydrateG,
    required double? currentWaterMl,
    required bool formalTrainingRecorded,
    required bool formalCardioAtLeast30Minutes,
    required double? trainingEnergyKcal,
    TrainingEnergyCalculationStatus? trainingEnergyStatus,
    double? formalWorkHours,
    MorningData? currentFormalStatus,
    bool useFormalSources = false,
  }) {
    final referenceBody = resolveReferenceBody(
      operationDate,
      statusHistory,
      referenceStatus: currentStatus,
      allowLatestRecorded: useFormalSources,
    );
    final weight = referenceBody.weight.value;
    final workHours = useFormalSources
        ? formalWorkHours
        : currentStatus?.workHours;
    final components = const OperationEngine().burnContributions(
      weightKg: weight ?? 0,
      workHours: workHours ?? 0,
    );
    final weightBurn = weight == null ? null : components.weightKcal;
    final workBurn = workHours == null ? null : components.workKcal;
    final estimatedBaseBurn = weightBurn == null || workBurn == null
        ? null
        : weightBurn + workBurn;
    final estimatedBurn =
        estimatedBaseBurn == null || trainingEnergyKcal == null
        ? null
        : estimatedBaseBurn + trainingEnergyKcal;

    final calories = _calories(currentCaloriesKcal, estimatedBurn);
    final protein = _protein(currentProteinG, referenceBody.leanMassKg);
    final macroTargets = _macros(
      calories: calories,
      protein: protein,
      currentFatG: currentFatG,
      currentCarbohydrateG: currentCarbohydrateG,
    );
    return DynamicDailyTargetResult(
      ruleVersion: DynamicDailyTargetResult.currentRuleVersion,
      referenceBody: referenceBody,
      estimatedBaseBurnKcal: estimatedBaseBurn,
      estimatedTotalBurnKcal: estimatedBurn,
      exerciseKcal: trainingEnergyKcal,
      weightBurnKcal: weightBurn,
      workBurnKcal: workBurn,
      currentFormalStatus: currentFormalStatus,
      recordedWorkMinutes: currentFormalStatus == null || workHours == null
          ? null
          : (workHours * 60).round(),
      exerciseStatus: trainingEnergyStatus,
      calories: calories,
      protein: protein,
      fat: macroTargets.fat,
      carbohydrate: macroTargets.carbohydrate,
      water: _water(
        current: currentWaterMl,
        referenceWeightKg: weight,
        formalTrainingRecorded: formalTrainingRecorded,
        formalCardioAtLeast30Minutes: formalCardioAtLeast30Minutes,
      ),
    );
  }

  static double? baseBurn(double? weight, double? workHours) =>
      weight == null || workHours == null
      ? null
      : const OperationEngine().estimateTDEEFromFacts(
          weightKg: weight,
          workHours: workHours,
        );

  static ReferenceBodyState resolveReferenceBody(
    String operationDate,
    Iterable<MorningData> history, {
    MorningFact? referenceStatus,
    bool allowLatestRecorded = true,
  }) {
    final weight = _reference(
      operationDate,
      history,
      (record) => record.weight,
      (value) => value > 0,
    );
    final bodyFat = _reference(
      operationDate,
      history,
      (record) => record.bodyFat,
      (value) => value >= 0 && value <= 100,
    );
    final fallbackIsHistorical =
        referenceStatus != null &&
        _localDate(referenceStatus.date) != operationDate;
    final fallbackStatus = allowLatestRecorded
        ? _latestWeightRecord(operationDate, history)
        : null;
    final resolvedWeight = weight.value == null && fallbackIsHistorical
        ? _fallbackReference(referenceStatus.weight, (value) => value > 0)
        : weight.value == null && allowLatestRecorded
        ? _fallbackReference(
            fallbackStatus?.weight,
            (v) => v > 0,
            date: fallbackStatus == null
                ? null
                : _statusLocalDate(fallbackStatus),
          )
        : weight;
    final resolvedBodyFat = bodyFat.value == null && fallbackIsHistorical
        ? _fallbackReference(
            referenceStatus.bodyFat,
            (value) => value >= 0 && value <= 100,
          )
        : bodyFat.value == null && allowLatestRecorded
        ? _fallbackReference(
            fallbackStatus != null &&
                    _statusLocalDate(fallbackStatus) != operationDate
                ? fallbackStatus.bodyFat
                : null,
            (v) => v >= 0 && v <= 100,
          )
        : bodyFat;
    final leanMass =
        resolvedWeight.value == null || resolvedBodyFat.value == null
        ? null
        : resolvedWeight.value! * (1 - resolvedBodyFat.value! / 100);
    return ReferenceBodyState(
      weight: resolvedWeight,
      bodyFat: resolvedBodyFat,
      leanMassKg: leanMass,
    );
  }

  static MorningData? _latestWeightRecord(
    String operationDate,
    Iterable<MorningData> history,
  ) {
    MorningData? latest;
    for (final record in history) {
      final date = _statusLocalDate(record);
      final weight = record.weight;
      if (date == null ||
          date.compareTo(operationDate) > 0 ||
          weight == null ||
          !weight.isFinite ||
          weight <= 0) {
        continue;
      }
      if (latest == null || record.date.compareTo(latest.date) > 0) {
        latest = record;
      }
    }
    return latest;
  }

  static String? _statusLocalDate(MorningData record) =>
      record.date.length >= 10 && DateTime.tryParse(record.date) != null
      ? record.date.substring(0, 10)
      : null;

  static DerivedBodyReference _fallbackReference(
    double? value,
    bool Function(double value) valid, {
    String? date,
  }) {
    if (value == null || !value.isFinite || !valid(value)) {
      return const DerivedBodyReference.notAvailable();
    }
    return DerivedBodyReference(
      value: value,
      sourceType: BodyReferenceSourceType.latestRecordedFallback,
      sourceLocalDate: date,
      sampleCount: 1,
      windowDays: 1,
    );
  }

  static DerivedBodyReference _reference(
    String operationDate,
    Iterable<MorningData> history,
    double? Function(MorningData record) select,
    bool Function(double value) valid,
  ) {
    final target = DateTime.parse(operationDate);
    List<double> valuesFor(int days) {
      final start = DateTime.utc(
        target.year,
        target.month,
        target.day - days + 1,
      ).toIso8601String().substring(0, 10);
      return [
        for (final record in history)
          if (_statusLocalDate(record) case final String date)
            if (date.compareTo(start) >= 0 &&
                date.compareTo(operationDate) <= 0)
              if (select(record) case final double value)
                if (value.isFinite && valid(value)) value,
      ];
    }

    final seven = valuesFor(7);
    if (seven.length >= 3) {
      return DerivedBodyReference(
        value: _mean(seven),
        sourceType: BodyReferenceSourceType.sevenDayMean,
        sampleCount: seven.length,
        windowDays: 7,
      );
    }
    final fourteen = valuesFor(14);
    if (fourteen.length >= 3) {
      return DerivedBodyReference(
        value: _mean(fourteen),
        sourceType: BodyReferenceSourceType.fourteenDayMean,
        sampleCount: fourteen.length,
        windowDays: 14,
      );
    }
    for (final record in history) {
      if (_statusLocalDate(record) != operationDate) continue;
      final value = select(record);
      if (value != null && value.isFinite && valid(value)) {
        return DerivedBodyReference(
          value: value,
          sourceType: BodyReferenceSourceType.measuredToday,
          sourceLocalDate: operationDate,
          sampleCount: 1,
          windowDays: 1,
        );
      }
    }
    return const DerivedBodyReference.notAvailable();
  }

  static DynamicRangeTarget _calories(double? current, double? burn) {
    if (burn == null) {
      return DynamicRangeTarget(
        current: current,
        low: null,
        high: null,
        availability: DynamicTargetAvailability.notAvailable,
        state: DynamicTargetState.neutral,
      );
    }
    final low = burn * 0.75;
    final high = burn * 0.85;
    final state = current == null
        ? DynamicTargetState.neutral
        : current < burn * 0.60
        ? DynamicTargetState.redLow
        : current < low
        ? DynamicTargetState.yellowLow
        : current <= high
        ? DynamicTargetState.green
        : current <= burn
        ? DynamicTargetState.yellowHigh
        : DynamicTargetState.redHigh;
    return DynamicRangeTarget(
      current: current,
      low: low,
      high: high,
      availability: DynamicTargetAvailability.available,
      state: state,
    );
  }

  static DynamicRangeTarget _protein(double? current, double? leanMass) {
    if (leanMass == null) {
      return DynamicRangeTarget(
        current: current,
        low: null,
        high: null,
        availability: DynamicTargetAvailability.notAvailable,
        state: DynamicTargetState.neutral,
      );
    }
    final low = leanMass * 1.8;
    final high = leanMass * 2.2;
    final state = current == null
        ? DynamicTargetState.neutral
        : current < low * 0.70
        ? DynamicTargetState.redLow
        : current < low
        ? DynamicTargetState.yellowLow
        : current <= high
        ? DynamicTargetState.green
        : current <= high * 1.30
        ? DynamicTargetState.greenHigh
        : DynamicTargetState.yellowHigh;
    return DynamicRangeTarget(
      current: current,
      low: low,
      high: high,
      availability: DynamicTargetAvailability.available,
      state: state,
    );
  }

  /// Fat is a transparent 25–30% energy range. Carbohydrate receives the
  /// remaining energy after the existing calorie and protein targets plus the
  /// midpoint fat reference; this keeps the macro targets reconcilable.
  static _MacroTargets _macros({
    required DynamicRangeTarget calories,
    required DynamicRangeTarget protein,
    required double? currentFatG,
    required double? currentCarbohydrateG,
  }) {
    final calorieLow = calories.low;
    final calorieHigh = calories.high;
    final proteinLow = protein.low;
    final proteinHigh = protein.high;
    if (calorieLow == null ||
        calorieHigh == null ||
        proteinLow == null ||
        proteinHigh == null) {
      return _MacroTargets.unavailable(
        currentFatG: currentFatG,
        currentCarbohydrateG: currentCarbohydrateG,
      );
    }
    final calorieTarget = (calorieLow + calorieHigh) / 2;
    final proteinTarget = (proteinLow + proteinHigh) / 2;
    final fatLow = calorieTarget * .25 / 9;
    final fatHigh = calorieTarget * .30 / 9;
    final fatReference = (fatLow + fatHigh) / 2;
    final carbohydrateTarget =
        (calorieTarget - proteinTarget * 4 - fatReference * 9) / 4;
    if (!carbohydrateTarget.isFinite || carbohydrateTarget < 0) {
      return _MacroTargets.unavailable(
        currentFatG: currentFatG,
        currentCarbohydrateG: currentCarbohydrateG,
      );
    }
    return _MacroTargets(
      fat: DynamicRangeTarget(
        current: currentFatG,
        low: fatLow,
        high: fatHigh,
        availability: DynamicTargetAvailability.available,
        state: _rangeState(currentFatG, fatLow, fatHigh),
      ),
      carbohydrate: DynamicRangeTarget(
        current: currentCarbohydrateG,
        low: carbohydrateTarget * .95,
        high: carbohydrateTarget * 1.05,
        availability: DynamicTargetAvailability.available,
        state: _rangeState(
          currentCarbohydrateG,
          carbohydrateTarget * .95,
          carbohydrateTarget * 1.05,
        ),
      ),
    );
  }

  static DynamicTargetState _rangeState(
    double? current,
    double low,
    double high,
  ) {
    if (current == null) return DynamicTargetState.neutral;
    if (current < low) return DynamicTargetState.yellowLow;
    if (current > high) return DynamicTargetState.yellowHigh;
    return DynamicTargetState.green;
  }

  static DynamicWaterTarget _water({
    required double? current,
    required double? referenceWeightKg,
    required bool formalTrainingRecorded,
    required bool formalCardioAtLeast30Minutes,
  }) {
    if (referenceWeightKg == null) {
      return DynamicWaterTarget(
        current: current,
        baseTargetMl: null,
        stepsAdjustmentMl: 0,
        trainingAdjustmentMl: formalTrainingRecorded ? 250 : 0,
        cardioAdjustmentMl: formalCardioAtLeast30Minutes ? 250 : 0,
        finalTargetMl: null,
        availability: DynamicTargetAvailability.notAvailable,
        state: DynamicTargetState.neutral,
        trainingAdjustmentSource: formalTrainingRecorded
            ? TrainingAdjustmentSource.formalRecord
            : TrainingAdjustmentSource.noneConfirmed,
      );
    }
    final base = (referenceWeightKg * 30).clamp(2500.0, 3500.0);
    final trainingAdjustment = formalTrainingRecorded ? 250.0 : 0.0;
    final cardioAdjustment = formalCardioAtLeast30Minutes ? 250.0 : 0.0;
    final target = base + trainingAdjustment + cardioAdjustment;
    const availability = DynamicTargetAvailability.available;
    final state =
        availability != DynamicTargetAvailability.available ||
            current == null ||
            current < target
        ? DynamicTargetState.neutral
        : DynamicTargetState.green;
    return DynamicWaterTarget(
      current: current,
      baseTargetMl: base,
      stepsAdjustmentMl: 0,
      trainingAdjustmentMl: trainingAdjustment,
      cardioAdjustmentMl: cardioAdjustment,
      finalTargetMl: target,
      availability: availability,
      state: state,
      trainingAdjustmentSource: formalTrainingRecorded
          ? TrainingAdjustmentSource.formalRecord
          : TrainingAdjustmentSource.noneConfirmed,
    );
  }

  static double _mean(List<double> values) =>
      values.fold<double>(0, (sum, value) => sum + value) / values.length;

  static String _localDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

class _MacroTargets {
  const _MacroTargets({required this.fat, required this.carbohydrate});
  factory _MacroTargets.unavailable({
    required double? currentFatG,
    required double? currentCarbohydrateG,
  }) => _MacroTargets(
    fat: DynamicRangeTarget(
      current: currentFatG,
      low: null,
      high: null,
      availability: DynamicTargetAvailability.notAvailable,
      state: DynamicTargetState.neutral,
    ),
    carbohydrate: DynamicRangeTarget(
      current: currentCarbohydrateG,
      low: null,
      high: null,
      availability: DynamicTargetAvailability.notAvailable,
      state: DynamicTargetState.neutral,
    ),
  );
  final DynamicRangeTarget fat;
  final DynamicRangeTarget carbohydrate;
}
