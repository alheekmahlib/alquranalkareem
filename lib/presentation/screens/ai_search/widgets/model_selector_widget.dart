part of '../ai_search.dart';

/// قائمة منسدلة لاختيار نموذج LLM (بنمط SectionFilterWidget).
///
/// تظهر المزودين عند إعداد وسيط مداد.
class ModelSelectorWidget extends StatelessWidget {
  final Color? textColor;
  final Color? backgroundColor;
  ModelSelectorWidget({super.key, this.textColor, this.backgroundColor});

  final ctrl = AiSearchController.instance;

  @override
  Widget build(BuildContext context) {
    final providers = ctrl.availableProviders;
    // The provider list depends on build configuration, not an observable.
    if (providers.isEmpty) return const SizedBox.shrink();

    return Obx(() {
      final theme = context.theme;
      final selected = ctrl.state.selectedProvider.value;

      // dropdown_button2 looks up material_ui's Material, not the
      // flutter/material one the app's Scaffold provides.
      return mui.Material(
        type: mui.MaterialType.transparency,
        child: DropdownButton2<LlmProvider>(
          isExpanded: false,
          underline: const SizedBox.shrink(),
          customButton: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color:
                  backgroundColor?.withValues(alpha: 0.2) ??
                  theme.colorScheme.surface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 16,
                  color:
                      backgroundColor ??
                      theme.colorScheme.surface.withValues(alpha: 0.6),
                ),
                const Gap(4),
                Text(
                  selected.displayName,
                  style: AppTextStyles.titleMedium(
                    height: 2,
                    fontSize: 13,
                    color: textColor ?? theme.colorScheme.surface,
                  ),
                ),
              ],
            ),
          ),
          isDense: true,
          items: providers.map((provider) {
            final isSelected = provider.id == selected.id;
            return DropdownItem<LlmProvider>(
              value: provider,
              // صف واحد بسيط (لا Column) لتفادي الفيض.
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected ? Icons.check_circle : Icons.circle_outlined,
                      size: 18,
                      color: isSelected
                          ? theme.colorScheme.surface.withValues(alpha: 0.8)
                          : theme.colorScheme.surface.withValues(alpha: 0.4),
                    ),
                    const Gap(10),
                    Expanded(
                      child: Text(
                        provider.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: theme.colorScheme.surface,
                        ),
                      ),
                    ),
                    if (provider.isFreeUnlimited)
                      Text(
                        'freeUnlimited'.tr,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.surface.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
          onChanged: (provider) {
            if (provider != null) {
              ctrl.selectProvider(provider);
            }
          },
          dropdownStyleData: DropdownStyleData(
            direction: DropdownDirection.left,
            isOverButton: true,
            maxHeight: 300,
            width: 220,
            padding: null,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.surface.withValues(alpha: 0.1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            scrollbarTheme: mui.ScrollbarThemeData(
              radius: const Radius.circular(4),
              thickness: WidgetStateProperty.all(4),
            ),
          ),
          menuItemStyleData: MenuItemStyleData(
            padding: EdgeInsets.zero,
            overlayColor: WidgetStateProperty.all(Colors.transparent),
          ),
        ),
      );
    });
  }
}
