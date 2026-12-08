import 'package:flutter/material.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/state/app_initialization_state.dart';

import '../../core/widgets/ambient_page_scaffold.dart';
import '../../core/widgets/mixed_script_text.dart';
import '../../core/widgets/operation_description.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/section_header.dart';
import '../operation_date/services/operation_date_service.dart';
import '../repositories/app_repository_container.dart';
import '../schedule/pages/calendar_page.dart';
import '../themes/base_camp/base_camp_facility_entry_page.dart';
import '../themes/base_camp/base_camp_presentation.dart';

import 'widgets/morning_history_button.dart';
import 'widgets/morning_manual_card.dart';
import 'widgets/status_crt_back_button.dart';
import 'widgets/status_crt_monitor_title.dart';
import 'widgets/status_radial_spectrum_ambient.dart';

class MorningPage extends StatefulWidget {
  const MorningPage({super.key});

  @override
  State<MorningPage> createState() => _MorningPageState();
}

class _MorningPageState extends State<MorningPage> {
  late Future<bool> _statusExists = _currentStatusExists();

  Future<bool> _currentStatusExists() async {
    final localDate = (await const OperationDateService().current()).value;
    return await AppRepositoryRegistry.container.status.findByLocalDate(
          localDate,
        ) !=
        null;
  }

  void _refreshStatusEntry() {
    setState(() {
      _statusExists = _currentStatusExists();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.maybeOf(context)?.screen ==
        BaseCampScreen.morning) {
      return _buildBaseCampEntry(context);
    }
    return AmbientPageScaffold(
      appBar: operationAppBar(
        context,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        forceMaterialTransparency: true,
        centerTitle: true,
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const StatusCrtBackButton())
            : null,
        title: PresentationCapabilities.staticAppBarOf(context)
            ? const Text('STATUS')
            : const StatusCrtMonitorTitle(),
      ),
      ambient: (_) => const StatusAmbientBackground(),
      body: SingleChildScrollView(
        // Keep the pre-existing content origin below the AppBar while the
        // ambient itself paints through the status bar and CRT display.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          MediaQuery.paddingOf(context).top + kToolbarHeight + AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(icon: Icons.edit_note, title: 'STATUS ENTRY'),

            AppSpacing.gapSM,

            const OperationDescription(
              text:
                  '体重・睡眠・勤務情報など\n'
                  '本日の状態を記録します。',
            ),

            AppSpacing.gapMD,

            FutureBuilder<bool>(
              future: _statusExists,
              builder: (context, snapshot) {
                final statusExists = snapshot.data ?? false;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MorningManualCard(
                      enabled:
                          snapshot.connectionState == ConnectionState.done &&
                          !snapshot.hasError &&
                          !statusExists,
                      reportUnavailableTap:
                          snapshot.connectionState == ConnectionState.done &&
                          !snapshot.hasError &&
                          statusExists &&
                          !appInitializationController.value.isReadOnly,
                    ),
                    if (statusExists) ...[
                      AppSpacing.gapSM,
                      const OperationDescription(
                        text:
                            '本日のSTATUSは登録済みです。\n'
                            '編集する場合はRECORDから行ってください。',
                      ),
                    ],
                  ],
                );
              },
            ),

            AppSpacing.gapXL,

            const SectionHeader(icon: Icons.calendar_month, title: 'SCHEDULE'),

            AppSpacing.gapSM,

            OperationButton(
              icon: Icons.calendar_month,
              text: 'OPEN CALENDAR',
              frostedGradient: true,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CalendarPage(
                    ambientContext: CalendarAmbientContext.status,
                  ),
                ),
              ),
            ),

            AppSpacing.gapXL,

            const SectionHeader(icon: Icons.history, title: 'RECORD'),

            AppSpacing.gapSM,

            const OperationDescription(
              text:
                  '保存済みの状態履歴を\n'
                  '確認できます。',
            ),

            AppSpacing.gapMD,

            MorningHistoryButton(onReturn: _refreshStatusEntry),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseCampEntry(BuildContext context) => BaseCampFacilityEntryPage(
    title: 'STATUS',
    imageAsset: baseCampStatusEntryAsset,
    actions: [
      BaseCampFacilityEntryAction(
        description: '体重・睡眠・勤務情報など、本日の状態を記録します。',
        supplementary: FutureBuilder<bool>(
          future: _statusExists,
          builder: (context, snapshot) => snapshot.data == true
              ? const MixedScriptText('本日のSTATUSは登録済みです。編集はRECORDから行えます。')
              : const SizedBox.shrink(),
        ),
        child: FutureBuilder<bool>(
          future: _statusExists,
          builder: (context, snapshot) {
            final statusExists = snapshot.data ?? false;
            return MorningManualCard(
              enabled:
                  snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasError &&
                  !statusExists,
              reportUnavailableTap:
                  snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasError &&
                  statusExists &&
                  !appInitializationController.value.isReadOnly,
            );
          },
        ),
      ),
      BaseCampFacilityEntryAction(
        description: '作戦日程と予定をカレンダーで確認します。',
        child: OperationButton(
          icon: Icons.calendar_month,
          text: 'SCHEDULE',
          frostedGradient: true,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const CalendarPage(
                ambientContext: CalendarAmbientContext.status,
              ),
            ),
          ),
        ),
      ),
      BaseCampFacilityEntryAction(
        description: '保存済みの状態履歴を確認・編集します。',
        child: MorningHistoryButton(onReturn: _refreshStatusEntry),
      ),
    ],
  );
}
