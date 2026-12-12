import 'package:flutter/foundation.dart';

import '../../data/indexed_db/indexed_db_database.dart';
import '../../data/indexed_db/indexed_db_migration_metadata.dart';
import '../../data/indexed_db/indexed_db_schema.dart';
import '../../data/indexed_db/indexed_db_store_names.dart';
import '../../features/activity/migration/activity_legacy_reader.dart';
import '../../features/activity/migration/activity_migration_service.dart';
import '../../features/daily_log_confirmation/migration/daily_log_confirmation_legacy_reader.dart';
import '../../features/daily_log_confirmation/migration/daily_log_confirmation_migration_service.dart';
import '../../features/food/migration/food_legacy_reader.dart';
import '../../features/food/migration/food_migration_service.dart';
import '../../features/food/repository/indexed_db_food_repository.dart';
import '../../features/status/repositories/status_repository.dart';
import '../../features/training/models/training_record_read_model.dart';
import '../../features/notifications/services/notification_time_zone_normalization_service.dart';
import '../../features/operation_date/services/operation_state_bootstrap_service.dart';
import '../../features/operation_date/services/operation_date_service.dart';
import '../../features/operation_date/models/operation_state.dart';
import '../../features/operation_date/services/daily_finalize_coordinator_factory.dart';
import '../../features/operation_date/services/daily_finalize_recovery_service.dart';
import '../../features/repositories/app_repository_container.dart';
import '../../features/repositories/repository_exception.dart';
import '../../features/status/migration/status_legacy_reader.dart';
import '../../features/status/migration/status_migration_service.dart';
import '../../features/training/migration/training_legacy_reader.dart';
import '../../features/training/migration/legacy_trainings_migration_service.dart';
import '../../features/training/migration/training_migration_service.dart';
import '../../features/training/migration/training_record_shadow_migration_service.dart';
import '../../features/training/migration/custom_training_exercise_legacy_reader.dart';
import '../../features/training/migration/custom_training_exercise_migration_service.dart';
import '../../features/training/repository/indexed_db_custom_training_exercise_repository.dart';
import '../state/app_initialization_state.dart';
import 'daily_state_restore_service.dart';
import 'system_diagnostics.dart';

typedef DatabaseOpener = Future<IndexedDbDatabase> Function();
typedef RestoreDailyState = Future<void> Function();
typedef RecoverDailyFinalize = Future<void> Function();

class StartupInitializationService {
  final AppInitializationController controller;
  final DatabaseOpener _openDatabase;
  final RestoreDailyState? _restoreOverride;
  Future<void> _restore() =>
      _restoreOverride?.call() ?? DailyStateRestoreService.restore(force: true);
  final RecoverDailyFinalize? recoverDailyFinalize;
  final bool _isWeb;
  final Future<void> Function(Duration duration) _delay;

  Future<void>? _inFlight;
  String? _failedMigrationId;
  AppRepositoryContainer? _canonicalReadOnlyContainer;

  StartupInitializationService({
    AppInitializationController? controller,
    DatabaseOpener? openDatabase,
    RestoreDailyState? restore,
    this.recoverDailyFinalize,
    bool? isWeb,
    Future<void> Function(Duration duration)? delay,
  }) : controller = controller ?? appInitializationController,
       _openDatabase = openDatabase ?? openIndexedDbDatabase,
       _restoreOverride = restore,
       _isWeb = isWeb ?? kIsWeb,
       _delay = delay ?? Future<void>.delayed;

  Future<void> initialize() {
    final active = _inFlight;
    if (active != null) return active;
    final future = _initialize();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<void> retry() => initialize();

  Future<void> openReadOnly() async {
    if (!_isWeb) {
      await openLegacyReadOnly();
      return;
    }

    final container = _canonicalReadOnlyContainer;
    if (container == null) {
      controller.markFailed(
        errorCode: RepositoryErrorCode.verificationFailed.name,
        errorMessage: 'Canonical data is not available for read-only access.',
      );
      return;
    }

    AppRepositoryRegistry.install(container);
    controller.markLegacyReadOnly(
      message: 'Canonical data is available in read-only recovery mode.',
    );
    try {
      await OperationDateService(container.operationState).current();
      await _restore();
    } catch (_) {
      AppRepositoryRegistry.clear();
      controller.markFailed(
        errorCode: RepositoryErrorCode.verificationFailed.name,
        errorMessage: 'Canonical data could not be opened in read-only mode.',
      );
    }
  }

  Future<void> openLegacyReadOnly() async {
    AppRepositoryRegistry.clear();
    controller.markLegacyReadOnly(
      message: 'Legacy data is available in read-only mode.',
    );
    try {
      final invalidRecordCount = await SystemDiagnostics.instance
          .traceStage<int>('legacy_quarantine_scan', _legacyInvalidRecordCount);
      if (invalidRecordCount > 0) {
        controller.markLegacyReadOnly(
          message:
              '$invalidRecordCount legacy record(s) could not be read. '
              'Valid records remain available.',
        );
      }
      await _restore();
    } catch (error) {
      controller.markFailed(
        errorCode: RepositoryErrorCode.verificationFailed.name,
        errorMessage: 'Legacy data could not be restored.',
      );
      rethrow;
    }
  }

  Future<int> _legacyInvalidRecordCount() async {
    final counts = await Future.wait<int>([
      StatusLegacyReader().read().then((value) => value.invalidRecords.length),
      ActivityLegacyReader().read().then(
        (value) => value.invalidRecords.length,
      ),
      FoodLegacyReader().read().then((value) => value.invalidRecords.length),
      TrainingLegacyReader().read().then(
        (value) => value.invalidRecords.length,
      ),
      CustomTrainingExerciseLegacyReader().read().then(
        (value) => value.invalidRecords.length,
      ),
      DailyLogConfirmationLegacyReader().read().then(
        (value) => value.invalidRecords.length,
      ),
    ]);
    return counts.fold<int>(0, (total, count) => total + count);
  }

  Future<void> _initialize() async {
    AppRepositoryRegistry.beginStartup(controller: controller);
    _failedMigrationId = null;
    _canonicalReadOnlyContainer = null;
    controller.updateStage(InitializationStage.openingDatabase);

    if (!_isWeb) {
      await SystemDiagnostics.instance.traceStage<void>(
        'legacy_storage_open',
        openLegacyReadOnly,
      );
      return;
    }

    try {
      final diagnostics = SystemDiagnostics.instance;
      final database = await diagnostics.traceStage<IndexedDbDatabase>(
        'canonical_database_open',
        _openDatabase,
      );
      controller.updateStage(InitializationStage.upgradingSchema);
      if (database.schemaVersion != IndexedDbSchema.databaseVersion) {
        throw RepositoryException(
          operation: 'startup.schema',
          code: RepositoryErrorCode.verificationFailed,
          cause: StateError(
            'IndexedDB Schema Version ${IndexedDbSchema.databaseVersion} '
            'is required; opened ${database.schemaVersion}.',
          ),
        );
      }

      controller.updateStage(InitializationStage.checkingMigrations);
      await _runMigration(
        database,
        StatusMigrationService.migrationId,
        InitializationStage.migratingStatus,
        () => StatusMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        ActivityMigrationService.migrationId,
        InitializationStage.migratingActivity,
        () => ActivityMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        FoodMigrationService.migrationId,
        InitializationStage.migratingFood,
        () => FoodMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        TrainingMigrationService.migrationId,
        InitializationStage.migratingTraining,
        () => TrainingMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        TrainingRecordShadowMigrationService.migrationId,
        InitializationStage.migratingTraining,
        () => TrainingRecordShadowMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        LegacyTrainingsMigrationService.migrationId,
        InitializationStage.migratingTraining,
        () => LegacyTrainingsMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        CustomTrainingExerciseMigrationService.migrationId,
        InitializationStage.migratingCustomTrainingExercises,
        () => CustomTrainingExerciseMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        DailyLogConfirmationMigrationService.migrationId,
        InitializationStage.migratingConfirmation,
        () => DailyLogConfirmationMigrationService(database).migrate(),
      );
      await _runMigration(
        database,
        NotificationTimeZoneNormalizationService.migrationId,
        InitializationStage.checkingMigrations,
        () => NotificationTimeZoneNormalizationService(database).migrate(),
      );

      controller.updateStage(InitializationStage.verifyingRepositories);
      await diagnostics.traceStage<void>(
        'completed_migration_metadata_verification',
        () => _verifyMetadata(database),
      );
      final container = AppRepositoryContainer.indexedDb(database);
      final verified = await diagnostics.traceStage(
        'repository_verification',
        () => _verifyRepositories(container),
      );
      final operationSyncState = await diagnostics.traceStage(
        'operation_sync_state_restoration',
        container.operationSyncState.initializeIfAbsent,
      );
      await diagnostics.traceStage<void>(
        'operation_sync_history_verification',
        () async {
          await container.operationSyncHistory.list();
        },
      );
      final operationState = await diagnostics.traceStage(
        'operation_state_restoration',
        () => OperationStateBootstrapService(
          container.operationState,
          container.confirmation,
        ).bootstrap(),
      );
      _canonicalReadOnlyContainer = container;
      AppRepositoryRegistry.install(container);

      controller.updateStage(InitializationStage.restoringDailyState);
      Future<void> restoreVerifiedDailyState() =>
          diagnostics.traceStage<void>('daily_state_restoration', () async {
            if (_restoreOverride != null) return _restore();
            final date = await OperationDateService(
              container.operationState,
            ).current();
            return DailyStateRestoreService.restoreAfterVerification(
              localDate: date.value,
              status: verified.status,
              food: verified.food,
              training: verified.training,
              repositories: container,
            );
          });
      if (operationState.state.phase == OperationPhase.awaitingDebrief) {
        await diagnostics.traceStage<void>(
          'daily_finalize_awaiting_state_verification',
          () => DailyFinalizeCoordinatorFactory.production()
              .validateAwaitingState(operationState.state),
        );
        await restoreVerifiedDailyState();
      } else if (operationState.recoveryRequired) {
        controller.markReady(
          operationRecoveryRequired: true,
          operationPhase: operationState.state.phase.name,
          operationSyncRecoveryRequired: operationSyncState.requiresRecovery,
          operationSyncPhase: operationSyncState.phase.stableId,
        );
        final recover =
            recoverDailyFinalize ??
            () {
              final coordinator = DailyFinalizeCoordinatorFactory.production();
              return DailyFinalizeRecoveryService(
                container.operationState,
                coordinator,
              ).recoverIfRequired().then((_) {});
            };
        await diagnostics.traceStage<void>('daily_finalize_recovery', recover);
      } else {
        await restoreVerifiedDailyState();
      }
      final finalOperationState = await diagnostics.traceStage(
        'operation_state_final_verification',
        container.operationState.requireCurrent,
      );
      final finalOperationSyncState = await diagnostics.traceStage(
        'operation_sync_state_final_verification',
        container.operationSyncState.requireCurrent,
      );
      controller.markReady(
        operationRecoveryRequired: finalOperationState.requiresRecovery,
        operationPhase: finalOperationState.phase.name,
        operationSyncRecoveryRequired: finalOperationSyncState.requiresRecovery,
        operationSyncPhase: finalOperationSyncState.phase.stableId,
      );
      diagnostics.record('STARTUP_STAGE', 'STARTUP_GATE_COMPLETE');
    } catch (error) {
      AppRepositoryRegistry.clear();
      final repositoryError = error is RepositoryException ? error : null;
      controller.markFailed(
        errorCode: (repositoryError?.code ?? _errorCodeFor(error)).name,
        errorMessage: 'Application data initialization failed.',
        failedMigrationId: _failedMigrationId,
      );
    }
  }

  RepositoryErrorCode _errorCodeFor(Object error) {
    if (error is UnsupportedError) {
      return RepositoryErrorCode.platformUnsupported;
    }
    return switch (controller.value.currentStage) {
      InitializationStage.openingDatabase ||
      InitializationStage.upgradingSchema =>
        RepositoryErrorCode.databaseOpenFailed,
      InitializationStage.checkingMigrations ||
      InitializationStage.migratingStatus ||
      InitializationStage.migratingActivity ||
      InitializationStage.migratingFood ||
      InitializationStage.migratingTraining ||
      InitializationStage.migratingCustomTrainingExercises ||
      InitializationStage.migratingConfirmation =>
        RepositoryErrorCode.migrationFailed,
      InitializationStage.verifyingCustomTrainingExercises ||
      InitializationStage.verifyingRepositories ||
      InitializationStage.restoringDailyState ||
      InitializationStage.complete => RepositoryErrorCode.verificationFailed,
    };
  }

  Future<void> _runMigration(
    IndexedDbDatabase database,
    String migrationId,
    InitializationStage stage,
    Future<Object?> Function() run,
  ) async {
    _failedMigrationId = migrationId;
    controller.updateStage(stage);
    var leaseWaitCount = 0;
    await SystemDiagnostics.instance.traceStage<void>(
      'migration_check',
      () async {
        while (true) {
          final metadata = await _readMetadata(database, migrationId);
          final now = DateTime.now().toUtc();
          if (metadata != null &&
              metadata.status != IndexedDbMigrationStatus.completed &&
              metadata.leaseExpiresAt?.isAfter(now) == true) {
            leaseWaitCount++;
            await _delay(const Duration(milliseconds: 250));
            continue;
          }
          try {
            await run();
            final completed = await _readMetadata(database, migrationId);
            SystemDiagnostics.instance.record(
              'STARTUP_STAGE',
              'MIGRATION_CHECK_SUMMARY',
              fields: <String, Object?>{
                'migrationId': migrationId,
                'status': completed?.status.name ?? 'missing',
                'leaseWaitCount': leaseWaitCount,
                'leaseWaitMs': leaseWaitCount * 250,
                'quarantinedCounts': completed?.quarantinedCounts ?? const {},
              },
            );
            _failedMigrationId = null;
            return;
          } on RepositoryException {
            final latest = await _readMetadata(database, migrationId);
            if (latest != null &&
                latest.status != IndexedDbMigrationStatus.failed &&
                latest.status != IndexedDbMigrationStatus.completed &&
                latest.leaseExpiresAt?.isAfter(DateTime.now().toUtc()) ==
                    true) {
              leaseWaitCount++;
              await _delay(const Duration(milliseconds: 250));
              continue;
            }
            rethrow;
          }
        }
      },
      fields: <String, Object?>{
        'migrationId': migrationId,
        'initializationStage': stage.name,
      },
    );
  }

  Future<IndexedDbMigrationMetadata?> _readMetadata(
    IndexedDbDatabase database,
    String id,
  ) async {
    final value = await database.findById(
      IndexedDbStoreNames.migrationMetadata,
      id,
    );
    return value == null ? null : IndexedDbMigrationMetadata.fromRecord(value);
  }

  Future<void> _verifyMetadata(IndexedDbDatabase database) async {
    const ids = [
      StatusMigrationService.migrationId,
      ActivityMigrationService.migrationId,
      FoodMigrationService.migrationId,
      TrainingMigrationService.migrationId,
      TrainingRecordShadowMigrationService.migrationId,
      LegacyTrainingsMigrationService.migrationId,
      CustomTrainingExerciseMigrationService.migrationId,
      DailyLogConfirmationMigrationService.migrationId,
      NotificationTimeZoneNormalizationService.migrationId,
    ];
    final values = await database.runTransaction(
      storeNames: const [IndexedDbStoreNames.migrationMetadata],
      mode: IndexedDbTransactionMode.readOnly,
      action: (transaction) => Future.wait([
        for (final id in ids)
          transaction.findById(IndexedDbStoreNames.migrationMetadata, id),
      ]),
    );
    for (final (index, id) in ids.indexed) {
      final value = values[index];
      final metadata = value == null
          ? null
          : IndexedDbMigrationMetadata.fromRecord(value);
      if (metadata?.status != IndexedDbMigrationStatus.completed ||
          !IndexedDbSchema.supportsMigrationMetadataVersion(
            metadata!.targetDatabaseVersion,
          )) {
        throw RepositoryException(
          operation: 'startup.verifyMetadata',
          code: RepositoryErrorCode.verificationFailed,
          cause: StateError('Migration is incomplete: $id'),
        );
      }
    }
  }

  Future<
    ({
      StatusReadResult status,
      FoodReadResult food,
      List<TrainingRecordReadModel> training,
    })
  >
  _verifyRepositories(AppRepositoryContainer container) async {
    final diagnostics = SystemDiagnostics.instance;
    final status = await diagnostics.traceStage(
      'repository_verify_status',
      container.status.findAllCanonical,
    );
    if (status.hasIssues) {
      throw _verificationFailure('STATUS contains unreadable records.');
    }
    await diagnostics.traceStage(
      'repository_verify_activity',
      container.activity.findAll,
    );
    await diagnostics.traceStage(
      'repository_verify_activity_drafts',
      container.activityDrafts.findAll,
    );
    final foodRepository = container.food as IndexedDbFoodRepository;
    final food = await diagnostics.traceStage(
      'repository_verify_food',
      foodRepository.findAllWithIssues,
    );
    if (food.hasIssues) {
      throw RepositoryException(
        operation: 'food.findAll',
        code: RepositoryErrorCode.partialCorruption,
        cause: food.issues,
      );
    }
    final training = await diagnostics.traceStage(
      'repository_verify_training',
      container.training.findAllRecords,
    );
    controller.updateStage(
      InitializationStage.verifyingCustomTrainingExercises,
    );
    final customRepository = container.customTrainingExercises;
    if (customRepository is IndexedDbCustomTrainingExerciseRepository) {
      final result = await customRepository.findAllWithIssues();
      if (result.hasIssues) {
        throw _verificationFailure(
          'Custom Training Exercises contain unreadable records.',
        );
      }
    } else {
      await customRepository.findAll();
    }
    controller.updateStage(InitializationStage.verifyingRepositories);
    await diagnostics.traceStage(
      'repository_verify_confirmation',
      container.confirmation.findAll,
    );
    diagnostics.record(
      'STARTUP_STAGE',
      'REPOSITORY_VERIFICATION_COUNTS',
      fields: {
        'status': status.records.length,
        'foodV1': food.records.length,
        'foodV2': food.dailyMeals.length,
        'effectiveTraining': training.length,
      },
    );
    return (status: status, food: food, training: training);
  }

  RepositoryException _verificationFailure(String message) {
    return RepositoryException(
      operation: 'startup.verifyRepositories',
      code: RepositoryErrorCode.verificationFailed,
      cause: StateError(message),
    );
  }
}
