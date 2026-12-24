import 'package:flutter/material.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';

import 'package:thingconnect/core/ui/app_confirm_dialog.dart';

abstract final class AgentFormTextStyles {
  static TextStyle? input(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.inkSoft,
      fontSize: 14,
      fontWeight: FontWeight.w400,
    );
  }
}

class AgentFormSection extends StatelessWidget {
  const AgentFormSection({
    required this.title,
    required this.child,
    this.description,
    super.key,
  });

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSectionHeader(
            title: title,
            description: description,
            titleStyle: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: AppColors.inkSoft),
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class AgentValueSlider extends StatelessWidget {
  const AgentValueSlider({
    required this.label,
    this.seed = false,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final String label;
  final double value;
  final bool seed;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
            Text(
              value.toStringAsFixed(1),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.inkSoft,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Slider(
          value: seed
              ? (value / (label == '语速' ? 20 : 2)).roundToDouble().clamp(-1, 1)
              : value.clamp(0.5, 2),
          min: seed ? -1 : 0.5,
          max: seed ? 1 : 2,
          divisions: seed ? 2 : 15,
          label: value.toStringAsFixed(1),
          onChanged: enabled
              ? (next) => onChanged(
                  seed
                      ? next * (label == '语速' ? 20 : 2)
                      : double.parse(next.toStringAsFixed(1)),
                )
              : null,
        ),
      ],
    );
  }
}

class AgentMultiSelect extends StatelessWidget {
  const AgentMultiSelect({
    required this.emptyLabel,
    required this.options,
    required this.optionsLoaded,
    required this.selectedIds,
    required this.canChange,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final String emptyLabel;
  final Map<String, String> options;
  final bool optionsLoaded;
  final Set<String> selectedIds;
  final bool Function(String id, bool listed) canChange;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final unmatchedIds =
        selectedIds
            .where((id) => !options.containsKey(id))
            .toList(growable: false)
          ..sort();
    if (options.isEmpty && unmatchedIds.isEmpty) {
      return Text(emptyLabel, style: Theme.of(context).textTheme.bodySmall);
    }
    return LayoutBuilder(
      builder: (_, constraints) {
        final chipWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth - AppSpacing.xs) / 2
            : null;
        Widget chipCell(Widget child) {
          if (chipWidth == null) {
            return child;
          }
          return SizedBox(width: chipWidth, child: child);
        }

        return Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            if (!optionsLoaded)
              Text(emptyLabel, style: Theme.of(context).textTheme.bodySmall),
            ...options.entries.map((entry) {
              final selected = selectedIds.contains(entry.key);
              return chipCell(
                _AgentMultiSelectItem(
                  key: ValueKey<String>('agent-resource-${entry.key}'),
                  label: entry.value,
                  selected: selected,
                  onTap: enabled && optionsLoaded
                      ? () async {
                          if (selected &&
                              !await showAppConfirmDialog(
                                context,
                                title: '解除关联',
                                message: '保存角色后将不再使用“${entry.value}”，资源会保留。',
                                confirmLabel: '解除关联',
                              )) {
                            return;
                          }
                          if (!context.mounted ||
                              !(context.widget as AgentMultiSelect).enabled) {
                            return;
                          }
                          if (!canChange(entry.key, true)) {
                            return;
                          }
                          final next = Set<String>.of(selectedIds);
                          selected
                              ? next.remove(entry.key)
                              : next.add(entry.key);
                          onChanged(next);
                        }
                      : null,
                ),
              );
            }),
            ...unmatchedIds.map(
              (id) => chipCell(
                _AgentMultiSelectItem(
                  key: ValueKey<String>(
                    optionsLoaded
                        ? 'agent-missing-resource-$id'
                        : 'agent-unverified-resource-$id',
                  ),
                  label: optionsLoaded ? '$id（已失效，可移除）' : '$id（目录未确认，已保留）',
                  selected: true,
                  onTap: enabled && optionsLoaded
                      ? () async {
                          if (!await showAppConfirmDialog(
                                context,
                                title: '清除失效关联',
                                message: '保存后将移除该关联。',
                                confirmLabel: '解除关联',
                              ) ||
                              !context.mounted ||
                              !(context.widget as AgentMultiSelect).enabled) {
                            return;
                          }
                          if (!canChange(id, false)) {
                            return;
                          }
                          final next = Set<String>.of(selectedIds)..remove(id);
                          onChanged(next);
                        }
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AgentMultiSelectItem extends StatelessWidget {
  const _AgentMultiSelectItem({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final foreground = enabled ? AppColors.inkSoft : AppColors.disabled;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.small),
          side: BorderSide(
            color: selected ? AppColors.primarySoft : AppColors.line,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.small),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (selected) ...<Widget>[
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: enabled
                        ? AppColors.primaryPressed
                        : AppColors.disabled,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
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
