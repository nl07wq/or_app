import 'package:flutter/material.dart';

import '../services/food_history_catalog_registration_store.dart';
import 'food_supply_v13.dart';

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
    final supply = isFoodSupply(context);
    final background = supply ? const Color(0xffe7ddbf) : colors.surface;
    final panel = supply ? const Color(0xfff1e8cf) : colors.surfaceContainer;
    final primary = supply ? const Color(0xff3e4936) : colors.primary;
    final ink = supply ? const Color(0xff3d4937) : colors.onSurface;
    final muted = supply ? const Color(0xff66705a) : colors.onSurfaceVariant;
    final outline = supply ? const Color(0xff9b8d6d) : colors.outlineVariant;
    final rows = beforeValues.keys
        .where(changedFields.contains)
        .toList(growable: false);
    return AlertDialog(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      title: DecoratedBox(
        decoration: BoxDecoration(
          color: supply ? const Color(0xff3e4936) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: supply ? 12 : 0,
            vertical: supply ? 9 : 0,
          ),
          child: Text(
            '食品DB登録後の反映',
            style: supply ? const TextStyle(color: Color(0xfff0e8d2)) : null,
          ),
        ),
      ),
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
                Text(
                  foodName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '履歴と食品DBの変更項目',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                for (final label in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: panel,
                        border: Border.all(color: outline),
                        borderRadius: BorderRadius.circular(supply ? 4 : 5),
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: ink,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                Text(
                                  '変更',
                                  style: TextStyle(
                                    color: primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '履歴: ${beforeValues[label]}',
                              style: TextStyle(color: muted),
                            ),
                            Text(
                              'DB: ${afterValues[label]}',
                              style: TextStyle(color: ink),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (mealImpact.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '記録も更新した場合の食事合計: $mealImpact',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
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
                    child: const Text('あとで選ぶ'),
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
