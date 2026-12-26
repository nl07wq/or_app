import 'package:flutter/material.dart';

import '../services/food_history_catalog_registration_store.dart';

class FoodHistoryCatalogReflectionDialog extends StatelessWidget {
  const FoodHistoryCatalogReflectionDialog({
    super.key,
    required this.foodName,
    required this.beforeValues,
    required this.afterValues,
    required this.changedFields,
    required this.mealImpact,
    this.recordUpdateDisabledReason,
  });

  final String foodName;
  final Map<String, String> beforeValues;
  final Map<String, String> afterValues;
  final Set<String> changedFields;
  final String mealImpact;
  final String? recordUpdateDisabledReason;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = beforeValues.keys.toList(growable: false);
    return AlertDialog(
      title: const Text('食品DB登録後の反映'),
      content: SizedBox(
        width: double.maxFinite,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .74,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(foodName, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text('履歴の値と、保存した食品DBの値を比較してください。'),
                const SizedBox(height: 10),
                for (final label in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: changedFields.contains(label)
                              ? colors.primary
                              : colors.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium,
                                  ),
                                ),
                                if (changedFields.contains(label))
                                  Text(
                                    '変更',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text('履歴: ${beforeValues[label]}'),
                            Text('DB: ${afterValues[label]}'),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Text('食事合計への影響: $mealImpact'),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const ValueKey('food-reflection-thumbnail-only'),
                    onPressed: () => Navigator.pop(
                      context,
                      FoodHistoryReflectionChoice.thumbnailOnly,
                    ),
                    child: const Text('サムネイルのみ反映'),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    key: const ValueKey('food-reflection-record-update'),
                    onPressed: recordUpdateDisabledReason == null
                        ? () => Navigator.pop(
                            context,
                            FoodHistoryReflectionChoice.recordUpdated,
                          )
                        : null,
                    child: const Text('記録も更新'),
                  ),
                ),
                if (recordUpdateDisabledReason != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      recordUpdateDisabledReason!,
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const ValueKey('food-reflection-database-only'),
                    onPressed: () => Navigator.pop(
                      context,
                      FoodHistoryReflectionChoice.databaseOnly,
                    ),
                    child: const Text('DBのみ登録'),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    key: const ValueKey('food-reflection-cancel'),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('キャンセル'),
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
