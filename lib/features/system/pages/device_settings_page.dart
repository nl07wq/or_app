import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/theme/app_spacing.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/widgets/operation_card.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/widgets/section_header.dart';
import 'package:or_app/features/notifications/widgets/notification_settings_card.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_operation_panel.dart';

import '../../../core/widgets/operation_app_bar.dart';

class DeviceSettingsPage extends StatelessWidget {
  const DeviceSettingsPage({super.key, this.controller});

  final DeviceSettingsController? controller;

  DeviceSettingsController get _controller =>
      controller ?? DeviceSettingsController.instance;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: operationAppBar(
      context,
      leading: const ActionableBackButton(),
      title: const Text('DEVICE SETTINGS'),
    ),
    body: ValueListenableBuilder<DeviceSettings>(
      valueListenable: _controller,
      builder: (context, settings, _) => ListView(
        key: const ValueKey('device-settings-content'),
        padding: AppSpacing.cardPadding,
        children: [
          const SectionHeader(icon: Icons.volume_up_outlined, title: 'AUDIO'),
          AppSpacing.gapSM,
          OperationCard(
            child: Column(
              children: [
                _SettingsSlider(
                  label: 'MASTER SE',
                  value: settings.masterVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(masterVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.success,
                  ),
                ),
                const Divider(),
                SwitchListTile.adaptive(
                  key: const ValueKey('device-settings-mute'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('MUTE'),
                  subtitle: const Text('OR-APPのフィードバック音を消音します。'),
                  value: settings.muted,
                  onChanged: (value) =>
                      _controller.update(settings.copyWith(muted: value)),
                ).inputFeedback(),
                const Divider(),
                _SettingsSlider(
                  label: 'COMMAND',
                  value: settings.commandVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(commandVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.success,
                  ),
                ),
                _SettingsSlider(
                  label: 'EXIT',
                  value: settings.exitVolume,
                  onChanged: (value) =>
                      _controller.update(settings.copyWith(exitVolume: value)),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.exit,
                  ),
                ),
                _SettingsSlider(
                  label: 'REJECTED',
                  value: settings.rejectedVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(rejectedVolume: value),
                  ),
                  onChangeEnd: (_) {
                    TouchRippleAudioDiagnostics.record(
                      'SYSTEM_REJECTED_SLIDER_RELEASED',
                    );
                    GlobalTouchRipple.previewFeedback(
                      TouchFeedbackSound.failure,
                    );
                  },
                ),
                _SettingsSlider(
                  label: 'AMBIENT',
                  value: settings.ambientVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(ambientVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.water,
                  ),
                ),
                _SettingsSlider(
                  label: 'PAGE FLIP',
                  value: settings.pageFlipSoundVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(pageFlipSoundVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.pageFlip,
                  ),
                ),
                _SettingsSlider(
                  label: 'CURSOR',
                  value: settings.cursorSoundVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(cursorSoundVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.cursor,
                  ),
                ),
                _SettingsSlider(
                  label: 'ENTER',
                  value: settings.enterSoundVolume,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(enterSoundVolume: value),
                  ),
                  onChangeEnd: (_) => GlobalTouchRipple.previewFeedback(
                    TouchFeedbackSound.enter,
                  ),
                ),
                const Divider(),
                const _SoundInventorySection(),
              ],
            ),
          ),
          if (TouchRippleAudioDiagnostics.enabled) ...[
            AppSpacing.gapSM,
            _AudioDiagnosticCard(),
          ],
          AppSpacing.gapXL,
          const SectionHeader(
            icon: Icons.notifications_outlined,
            title: 'NOTIFICATIONS',
          ),
          AppSpacing.gapSM,
          NotificationSettingsCard(
            settings: settings,
            onSettingsChanged: _controller.update,
          ),
          AppSpacing.gapXL,
          const SectionHeader(
            icon: Icons.palette_outlined,
            title: 'PRESENTATION',
          ),
          AppSpacing.gapSM,
          OperationCard(
            child: _PresentationThemeSelector(
              value: settings.presentationTheme,
              onChanged: (value) => _controller.update(
                settings.copyWith(presentationTheme: value),
              ),
            ),
          ),
          AppSpacing.gapXL,
          const SectionHeader(
            icon: Icons.brightness_6_outlined,
            title: 'DISPLAY',
          ),
          AppSpacing.gapSM,
          OperationCard(
            child: _SettingsSlider(
              label: 'APP BRIGHTNESS',
              value: settings.brightness,
              min: DeviceSettings.minimumBrightness,
              onChanged: (value) =>
                  _controller.update(settings.copyWith(brightness: value)),
            ),
          ),
          AppSpacing.gapXL,
          const SectionHeader(
            icon: Icons.auto_awesome_outlined,
            title: 'EFFECTS',
          ),
          AppSpacing.gapSM,
          OperationCard(
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  key: const ValueKey('device-settings-ripple'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('RIPPLE'),
                  subtitle: const Text('受動タップ時のガラスリップルを表示します。'),
                  value: settings.rippleEnabled,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(rippleEnabled: value),
                  ),
                ).inputFeedback(),
                const Divider(),
                _AmbientSystemControls(
                  circuitEnabled: settings.ambientCircuitEnabled,
                  processingEnabled: settings.ambientProcessingEnabled,
                  onCircuitChanged: (value) => _controller.update(
                    settings.copyWith(ambientCircuitEnabled: value),
                  ),
                  onProcessingChanged: (value) => _controller.update(
                    settings.copyWith(ambientProcessingEnabled: value),
                  ),
                ),
                const Divider(),
                _MidRearDensitySelector(
                  value: settings.commandCenterMidRearDensity,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(commandCenterMidRearDensity: value),
                  ),
                ),
                const Divider(),
                SwitchListTile.adaptive(
                  key: const ValueKey('device-settings-ambient-kinetic-field'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('AMBIENT KINETIC FIELD'),
                  subtitle: const Text('ACTIVITYの運動軌跡背景を表示します。'),
                  value: settings.ambientKineticFieldEnabled,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(ambientKineticFieldEnabled: value),
                  ),
                ).inputFeedback(),
                const Divider(),
                SwitchListTile.adaptive(
                  key: const ValueKey('device-settings-ambient-wildlife'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('AMBIENT WILDLIFE'),
                  subtitle: const Text('DashboardのWildlifeを表示します。'),
                  value: settings.ambientWildlifeEnabled,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(ambientWildlifeEnabled: value),
                  ),
                ).inputFeedback(),
                const Divider(),
                _ReducedMotionSelector(
                  value: settings.reducedMotion,
                  onChanged: (value) => _controller.update(
                    settings.copyWith(reducedMotion: value),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapLG,
        ],
      ),
    ),
  );
}

class _PresentationThemeSelector extends StatelessWidget {
  const _PresentationThemeSelector({
    required this.value,
    required this.onChanged,
  });

  final AppPresentationTheme value;
  final ValueChanged<AppPresentationTheme> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('APP THEME'),
      const SizedBox(height: 2),
      Text(
        'STANDARD keeps the released presentation. BASE CAMP is an independent visual copy.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      AppSpacing.gapSM,
      SegmentedButton<AppPresentationTheme>(
        key: const ValueKey('device-settings-presentation-theme'),
        segments: const [
          ButtonSegment(
            value: AppPresentationTheme.standard,
            label: Text('STANDARD'),
          ),
          ButtonSegment(
            value: AppPresentationTheme.baseCamp,
            label: Text('BASE CAMP'),
          ),
          ButtonSegment(
            value: AppPresentationTheme.classic,
            label: Text('CLASSIC'),
          ),
        ],
        selected: {value},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) onChanged(selection.first);
        },
      ).inputFeedback(),
      const SizedBox(height: 2),
      Text(
        'STANDARD interface without decorative animations.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _SoundInventorySection extends StatelessWidget {
  const _SoundInventorySection();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('SOUND INVENTORY'),
      AppSpacing.gapXS,
      const Text(
        'Active semantic feedback sounds. Previews use the current mute and channel levels.',
      ),
      AppSpacing.gapSM,
      for (final entry in touchFeedbackSoundInventory) ...[
        _SoundInventoryRow(entry: entry),
        if (entry != touchFeedbackSoundInventory.last) const Divider(),
      ],
    ],
  );
}

class _SoundInventoryRow extends StatelessWidget {
  const _SoundInventoryRow({required this.entry});

  final TouchFeedbackSoundInventoryEntry entry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.semanticName),
            const SizedBox(height: 2),
            Text(
              '${entry.volumeCategory}  •  ${entry.asset.split('/').last}',
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      IconButton(
        key: ValueKey('audio-preview-${entry.sound.name}'),
        tooltip: 'Preview ${entry.semanticName}',
        onPressed: () => GlobalTouchRipple.previewFeedback(entry.sound),
        icon: const Icon(Icons.play_arrow_rounded),
      ).actionableFeedback(role: ActionableFeedbackRole.silent),
    ],
  );
}

class _AudioDiagnosticCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<String>>(
    valueListenable: TouchRippleAudioDiagnostics.entries,
    builder: (context, entries, _) => OperationCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('AUDIO DIAGNOSTICS'),
          AppSpacing.gapSM,
          SelectableText(
            entries.isEmpty
                ? 'Run one test at a time. Every route uses the configured comparison volume.'
                : entries.join('\n'),
            key: const ValueKey('audio-diagnostics-report'),
          ),
          AppSpacing.gapSM,
          OperationButton(
            text: 'COPY AUDIO DIAGNOSTICS',
            icon: Icons.copy_outlined,
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: TouchRippleAudioDiagnostics.report),
              );
              if (context.mounted) {
                showBaseCampOperationNotice(
                  context,
                  title: 'AUDIO DIAGNOSTICS',
                  message: 'AUDIO DIAGNOSTICS COPIED',
                );
              }
            },
          ),
          AppSpacing.gapSM,
          OperationButton(
            text: 'CLEAR AUDIO DIAGNOSTICS',
            icon: Icons.delete_outline,
            onPressed: TouchRippleAudioDiagnostics.clear,
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-command-web-audio'),
            text: 'PLAY COMMAND: WEB AUDIO',
            icon: Icons.graphic_eq_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.success,
              TouchFeedbackDiagnosticRoute.webAudio,
            ),
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-command-audio-buffer'),
            text: 'PLAY COMMAND: AUDIO BUFFER',
            icon: Icons.memory_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.success,
              TouchFeedbackDiagnosticRoute.audioBuffer,
            ),
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-command-direct-html'),
            text: 'PLAY COMMAND: DIRECT HTML AUDIO',
            icon: Icons.volume_up_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.success,
              TouchFeedbackDiagnosticRoute.directHtml,
            ),
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-rejected-web-audio'),
            text: 'PLAY REJECTED: WEB AUDIO',
            icon: Icons.graphic_eq_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.failure,
              TouchFeedbackDiagnosticRoute.webAudio,
            ),
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-rejected-audio-buffer'),
            text: 'PLAY REJECTED: AUDIO BUFFER',
            icon: Icons.memory_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.failure,
              TouchFeedbackDiagnosticRoute.audioBuffer,
            ),
          ),
          AppSpacing.gapSM,
          OperationButton(
            key: const ValueKey('audio-diagnostic-rejected-direct-html'),
            text: 'PLAY REJECTED: DIRECT HTML AUDIO',
            icon: Icons.volume_up_outlined,
            feedbackRole: ActionableFeedbackRole.silent,
            onPressed: () => GlobalTouchRipple.previewDiagnosticFeedback(
              TouchFeedbackSound.failure,
              TouchFeedbackDiagnosticRoute.directHtml,
            ),
          ),
        ],
      ),
    ),
  );
}

class _AmbientSystemControls extends StatelessWidget {
  const _AmbientSystemControls({
    required this.circuitEnabled,
    required this.processingEnabled,
    required this.onCircuitChanged,
    required this.onProcessingChanged,
  });

  final bool circuitEnabled;
  final bool processingEnabled;
  final ValueChanged<bool> onCircuitChanged;
  final ValueChanged<bool> onProcessingChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final horizontal = constraints.maxWidth >= 620;
      final circuit = _AmbientSystemToggle(
        key: const ValueKey('device-settings-ambient-circuit'),
        surface: 'DASHBOARD',
        system: 'AMBIENT CIRCUIT',
        subtitle: 'DashboardのAmbient Circuitを表示します。',
        value: circuitEnabled,
        onChanged: onCircuitChanged,
      );
      final processing = _AmbientSystemToggle(
        key: const ValueKey('device-settings-ambient-processing'),
        surface: 'COMMAND CENTER',
        system: 'AMBIENT PROCESSING',
        subtitle: 'Command Centerの処理背景を表示します。',
        value: processingEnabled,
        onChanged: onProcessingChanged,
      );
      if (!horizontal) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [circuit, const Divider(), processing],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: circuit),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: processing),
        ],
      );
    },
  );
}

class _AmbientSystemToggle extends StatelessWidget {
  const _AmbientSystemToggle({
    super.key,
    required this.surface,
    required this.system,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String surface;
  final String system;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(surface, style: Theme.of(context).textTheme.labelSmall),
        Text(system),
      ],
    ),
    subtitle: Text(subtitle),
    value: value,
    onChanged: onChanged,
  ).inputFeedback();
}

class _MidRearDensitySelector extends StatelessWidget {
  const _MidRearDensitySelector({required this.value, required this.onChanged});

  final CommandCenterMidRearDensity value;
  final ValueChanged<CommandCenterMidRearDensity> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MID-REAR DENSITY'),
            Text('Command Centerの遠景データ密度を切り替えます。'),
          ],
        ),
      ),
      AppSpacing.gapSM,
      DropdownButton<CommandCenterMidRearDensity>(
        key: const ValueKey('device-settings-mid-rear-density'),
        value: value,
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
        items: [
          for (final density in CommandCenterMidRearDensity.values)
            DropdownMenuItem(
              value: density,
              child: Text(
                '${density.name.toUpperCase()} — ${density.streamsAt390}',
              ),
            ),
        ],
      ).inputFeedback(),
    ],
  );
}

class _SettingsSlider extends StatelessWidget {
  const _SettingsSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.min = 0,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double min;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    value: '${(value * 100).round()}%',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text('${(value * 100).round()}%'),
          ],
        ),
        Slider(
          key: ValueKey('device-settings-${label.toLowerCase()}-slider'),
          min: min,
          max: 1,
          value: value,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ).inputFeedback(),
      ],
    ),
  );
}

class _ReducedMotionSelector extends StatelessWidget {
  const _ReducedMotionSelector({required this.value, required this.onChanged});

  final ReducedMotionPreference value;
  final ValueChanged<ReducedMotionPreference> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('REDUCED MOTION'),
            Text('SYSTEMは端末のアクセシビリティ設定に従います。'),
          ],
        ),
      ),
      AppSpacing.gapSM,
      DropdownButton<ReducedMotionPreference>(
        key: const ValueKey('device-settings-reduced-motion'),
        value: value,
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
        items: const [
          DropdownMenuItem(
            value: ReducedMotionPreference.system,
            child: Text('SYSTEM'),
          ),
          DropdownMenuItem(
            value: ReducedMotionPreference.on,
            child: Text('ON'),
          ),
          DropdownMenuItem(
            value: ReducedMotionPreference.off,
            child: Text('OFF'),
          ),
        ],
      ).inputFeedback(),
    ],
  );
}
