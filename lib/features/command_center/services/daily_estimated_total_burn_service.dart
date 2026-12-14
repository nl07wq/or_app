import '../../../core/services/work_calculator.dart';
import '../../dashboard/models/dynamic_daily_target.dart';
import '../../dashboard/services/dynamic_daily_target_service.dart';
import '../../status/repositories/status_repository.dart';
import '../../training/repository/training_session_repository.dart';
import '../../training/services/training_energy_service.dart';

class DailyEstimatedTotalBurnResult {
  const DailyEstimatedTotalBurnResult({
    required this.totalBurnKcal,
    required this.weight,
  });

  final double totalBurnKcal;
  final DerivedBodyReference weight;
}

class DailyEstimatedTotalBurnService {
  final StatusRepository statusRepository;
  final TrainingSessionRepository trainingRepository;

  const DailyEstimatedTotalBurnService({
    required this.statusRepository,
    required this.trainingRepository,
  });

  Future<double?> calculate(String operationDate) async =>
      (await calculateWithSource(operationDate))?.totalBurnKcal;

  Future<DailyEstimatedTotalBurnResult?> calculateWithSource(
    String operationDate,
  ) async {
    final status = await statusRepository.findByLocalDate(operationDate);
    if (status == null) return null;
    final history = await statusRepository.findAllCanonical();
    final weight =
        DynamicDailyTargetEngine.resolveReferenceBody(operationDate, [
          status,
          ...history.records
              .where((record) => record.localDate != operationDate)
              .map((record) => record.data),
        ]).weight;
    final base = DynamicDailyTargetEngine.baseBurn(
      weight.value,
      WorkCalculator.canonicalNetHours(status),
    );
    if (base == null) return null;
    final records = await trainingRepository.findRecordsByLocalDate(
      operationDate,
    );
    final exercise = TrainingEnergyService.summarize(
      preferredRecords: records,
      localDate: operationDate,
    ).trainingEstimatedCaloriesKcal;
    if (exercise == null) return null;
    return DailyEstimatedTotalBurnResult(
      totalBurnKcal: base + exercise,
      weight: weight,
    );
  }
}
