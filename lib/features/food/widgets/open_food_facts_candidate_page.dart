import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../services/open_food_facts_lookup.dart';
import 'food_feature_chrome.dart';
import 'food_thumbnail.dart';

class OpenFoodFactsCandidatePage extends StatelessWidget {
  const OpenFoodFactsCandidatePage({
    super.key,
    required this.candidate,
    required this.supply,
  });

  final OpenFoodFactsCandidate candidate;
  final bool supply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = supply ? const Color(0xff3e4936) : theme.colorScheme.onSurface;
    final muted = supply
        ? const Color(0xff746b53)
        : theme.colorScheme.onSurfaceVariant;
    final surface = supply
        ? const Color(0xfff0e7cc)
        : theme.colorScheme.surface;
    final line = supply ? const Color(0xff9b8d6d) : theme.colorScheme.outline;
    final basis = candidate.basis;
    final canApply = candidate.name != null && basis != null;
    return FoodFeatureScaffold(
      supply: supply,
      appBar: foodFeatureAppBar(
        title: 'JAN CANDIDATE',
        leading: IconButton(
          tooltip: '戻る',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                color: supply
                    ? const Color(0xff3e4936)
                    : theme.colorScheme.primary,
                child: Text(
                  'OPEN FOOD FACTS · 商品候補',
                  style: TextStyle(
                    color: supply
                        ? const Color(0xfff0e9d2)
                        : theme.colorScheme.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: surface,
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(supply ? 4 : 12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final image = _CandidateImage(url: candidate.imageUrl);
                        final details = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              candidate.name ?? '商品名未設定',
                              style: TextStyle(
                                color: ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                              softWrap: true,
                            ),
                            if (candidate.brand != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                candidate.brand!,
                                style: TextStyle(color: muted),
                              ),
                            ],
                            if (candidate.quantityText != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                '内容量 · ${candidate.quantityText}',
                                style: TextStyle(color: muted),
                              ),
                            ],
                          ],
                        );
                        if (constraints.maxWidth < 320) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              image,
                              const SizedBox(height: AppSpacing.sm),
                              details,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            image,
                            const SizedBox(width: AppSpacing.md),
                            Expanded(child: details),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      '栄養値 · ${candidate.basisLabel}',
                      style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${_value(candidate.nutrition.calories)} kcal',
                      style: TextStyle(
                        color: ink,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _nutrient(
                          'P',
                          candidate.nutrition.protein,
                          const Color(0xff6c8054),
                        ),
                        _nutrient(
                          'F',
                          candidate.nutrition.fat,
                          const Color(0xffa77a46),
                        ),
                        _nutrient(
                          'C',
                          candidate.nutrition.carbohydrate,
                          const Color(0xff78918b),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'JAN · ${candidate.code}',
                      style: TextStyle(color: muted),
                    ),
                    Text(
                      '出典：Open Food Facts',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    if (basis == null || candidate.nutrition.isEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '栄養値が不足しているため、基準量を確認して手入力してください。',
                        style: TextStyle(color: ink),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                key: const ValueKey('off-candidate-apply'),
                onPressed: canApply
                    ? () => Navigator.pop(context, candidate)
                    : null,
                icon: const Icon(Icons.input),
                label: const Text('入力欄に反映'),
                style: FilledButton.styleFrom(
                  backgroundColor: supply
                      ? const Color(0xff526748)
                      : theme.colorScheme.primary,
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton(
                key: const ValueKey('off-candidate-cancel'),
                onPressed: () => Navigator.pop(context),
                child: const Text('戻る・反映しない'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nutrient(String label, double? value, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      '$label · ${_value(value)} g',
      style: TextStyle(color: color, fontWeight: FontWeight.w700),
    ),
  );

  String _value(double? value) => value == null ? '未設定' : _format(value);

  String _format(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}

class _CandidateImage extends StatelessWidget {
  const _CandidateImage({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 88,
      height: 88,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: url == null
            ? const FoodThumbnail(visualKey: null, size: 88)
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const FoodThumbnail(visualKey: null, size: 88),
              ),
      ),
    );
  }
}
