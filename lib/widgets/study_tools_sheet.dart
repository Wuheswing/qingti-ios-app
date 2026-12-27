import 'package:flutter/material.dart';

import '../models/question.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

enum StudyScopeFilter {
  all('全部题目'),
  wrongOnly('仅看错题'),
  favoriteOnly('仅看收藏');

  final String label;
  const StudyScopeFilter(this.label);
}

Future<void> showStudyToolsSheet({
  required BuildContext context,
  required AppStateController appState,
  required Question? currentQuestion,
  required List<String> availableChapters,
  required String? selectedChapter,
  Map<QuestionType, int> availableTypeCounts = const {},
  QuestionType? selectedTypeFilter,
  required StudyScopeFilter scopeFilter,
  required bool isRandomOrder,
  required bool isWideScreen,
  required VoidCallback onOpenWebSearch,
  required ValueChanged<String?> onSelectChapter,
  ValueChanged<QuestionType?>? onSelectTypeFilter,
  required ValueChanged<StudyScopeFilter> onSelectScope,
  required ValueChanged<bool> onToggleRandom,
  VoidCallback? onCreateQuestion,
  VoidCallback? onEditQuestion,
  VoidCallback? onDeleteQuestion,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StudyToolsSheet(
      appState: appState,
      currentQuestion: currentQuestion,
      availableChapters: availableChapters,
      selectedChapter: selectedChapter,
      availableTypeCounts: availableTypeCounts,
      selectedTypeFilter: selectedTypeFilter,
      scopeFilter: scopeFilter,
      isRandomOrder: isRandomOrder,
      isWideScreen: isWideScreen,
      onOpenWebSearch: () {
        Navigator.of(ctx).pop();
        onOpenWebSearch();
      },
      onSelectChapter: (chapter) {
        Navigator.of(ctx).pop();
        onSelectChapter(chapter);
      },
      onSelectTypeFilter: onSelectTypeFilter == null
          ? null
          : (type) {
              Navigator.of(ctx).pop();
              onSelectTypeFilter(type);
            },
      onSelectScope: (scope) {
        Navigator.of(ctx).pop();
        onSelectScope(scope);
      },
      onToggleRandom: (random) {
        Navigator.of(ctx).pop();
        onToggleRandom(random);
      },
      onCreateQuestion: onCreateQuestion == null
          ? null
          : () {
              Navigator.of(ctx).pop();
              onCreateQuestion();
            },
      onEditQuestion: onEditQuestion == null
          ? null
          : () {
              Navigator.of(ctx).pop();
              onEditQuestion();
            },
      onDeleteQuestion: onDeleteQuestion == null
          ? null
          : () {
              Navigator.of(ctx).pop();
              onDeleteQuestion();
            },
    ),
  );
}

class StudyToolsSheet extends StatelessWidget {
  final AppStateController appState;
  final Question? currentQuestion;
  final List<String> availableChapters;
  final String? selectedChapter;
  final Map<QuestionType, int> availableTypeCounts;
  final QuestionType? selectedTypeFilter;
  final StudyScopeFilter scopeFilter;
  final bool isRandomOrder;
  final bool isWideScreen;
  final VoidCallback onOpenWebSearch;
  final ValueChanged<String?> onSelectChapter;
  final ValueChanged<QuestionType?>? onSelectTypeFilter;
  final ValueChanged<StudyScopeFilter> onSelectScope;
  final ValueChanged<bool> onToggleRandom;
  final VoidCallback? onCreateQuestion;
  final VoidCallback? onEditQuestion;
  final VoidCallback? onDeleteQuestion;

  const StudyToolsSheet({
    super.key,
    required this.appState,
    required this.currentQuestion,
    required this.availableChapters,
    required this.selectedChapter,
    this.availableTypeCounts = const {},
    this.selectedTypeFilter,
    required this.scopeFilter,
    required this.isRandomOrder,
    required this.isWideScreen,
    required this.onOpenWebSearch,
    required this.onSelectChapter,
    this.onSelectTypeFilter,
    required this.onSelectScope,
    required this.onToggleRandom,
    this.onCreateQuestion,
    this.onEditQuestion,
    this.onDeleteQuestion,
  });

  static const List<({String label, double scale})> _fontPresets = [
    (label: '小', scale: 0.9),
    (label: '标准', scale: 1.0),
    (label: '大', scale: 1.15),
    (label: '特大', scale: 1.3),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final settings = appState.settings;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bgColor =
            isDark ? AppColors.darkSurface : AppColors.lightBackground;
        final cardColor =
            isDark ? AppColors.darkBackground : AppColors.lightSurface;
        final primaryGreen =
            isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
        final dividerColor =
            isDark ? AppColors.darkDivider : AppColors.divider;

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Material(
              color: bgColor,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: dividerColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '学习工具箱',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // 1. Web search / AI extension button
                    if (currentQuestion != null)
                      Material(
                        color: isDark
                            ? AppColors.darkAnswerCard
                            : AppColors.answerCardMint,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: onOpenWebSearch,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          leading: Icon(
                            Icons.manage_search_rounded,
                            color: primaryGreen,
                          ),
                          title: Text(
                            '联网搜题 / 查延伸解析',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            isWideScreen
                                ? '打开联网检索与 AI 深度解析面板'
                                : '一键检索百度、百科、知乎及 AI 考点解析',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: primaryGreen,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),

                    // 2. Switches: Mask memorize, Dark mode, Auto next, iPad side panel
                    Material(
                      color: cardColor,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: dividerColor),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile.adaptive(
                            value: settings.maskAnswerInMemorize,
                            activeTrackColor: primaryGreen,
                            title: const Text('遮挡背题（挖空回忆）'),
                            subtitle: const Text(
                              '背题模式下默认遮罩答案，轻触或按空格键揭晓',
                              style: TextStyle(fontSize: 12.5),
                            ),
                            secondary: const Icon(Icons.visibility_off_outlined),
                            onChanged: (val) => appState.updateSettings(
                              settings.copyWith(maskAnswerInMemorize: val),
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          SwitchListTile.adaptive(
                            value: settings.ipadShowSidePanel,
                            activeTrackColor: primaryGreen,
                            title: const Text('iPad 右侧检索分栏'),
                            subtitle: Text(
                              isWideScreen
                                  ? '当前宽屏已支持右侧常驻联网解析分栏'
                                  : '在 iPad 横屏或宽屏 (>=920px) 时常驻展示右侧检索栏',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            secondary:
                                const Icon(Icons.vertical_split_outlined),
                            onChanged: (val) => appState.updateSettings(
                              settings.copyWith(ipadShowSidePanel: val),
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          SwitchListTile.adaptive(
                            value: settings.darkMode,
                            activeTrackColor: primaryGreen,
                            title: const Text('夜间深色护眼'),
                            secondary: const Icon(Icons.dark_mode_outlined),
                            onChanged: (val) => appState.updateSettings(
                              settings.copyWith(darkMode: val),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Font size scale
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.format_size_rounded, size: 19),
                              SizedBox(width: 8),
                              Text(
                                '字号调节',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final preset in _fontPresets)
                                ChoiceChip(
                                  label: Text(preset.label),
                                  selected: (settings.fontScale - preset.scale)
                                          .abs() <
                                      0.04,
                                  onSelected: (_) => appState.updateSettings(
                                    settings.copyWith(fontScale: preset.scale),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. Scope & Chapter Filter
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.filter_alt_outlined, size: 19),
                              SizedBox(width: 8),
                              Text(
                                '刷题范围与顺序',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final scope in StudyScopeFilter.values)
                                ChoiceChip(
                                  label: Text(scope.label),
                                  selected: scopeFilter == scope,
                                  onSelected: (_) => onSelectScope(scope),
                                ),
                              FilterChip(
                                label: const Text('随机乱序'),
                                selected: isRandomOrder,
                                onSelected: onToggleRandom,
                              ),
                            ],
                          ),
                          if (availableTypeCounts.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Text(
                              '按题型专项刷题',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('全部题型'),
                                  selected: selectedTypeFilter == null,
                                  onSelected: (_) =>
                                      onSelectTypeFilter?.call(null),
                                ),
                                for (final type in QuestionType.values)
                                  if ((availableTypeCounts[type] ?? 0) > 0)
                                    ChoiceChip(
                                      label: Text(
                                        '${type.label} (${availableTypeCounts[type]})',
                                      ),
                                      selected: selectedTypeFilter == type,
                                      onSelected: (_) =>
                                          onSelectTypeFilter?.call(type),
                                    ),
                              ],
                            ),
                          ],
                          if (availableChapters.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Text(
                              '章节筛选',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('全部章节'),
                                  selected: selectedChapter == null,
                                  onSelected: (_) => onSelectChapter(null),
                                ),
                                for (final ch in availableChapters)
                                  ChoiceChip(
                                    label: Text(ch),
                                    selected: selectedChapter == ch,
                                    onSelected: (_) => onSelectChapter(ch),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 5. Question CRUD actions
                    if (onCreateQuestion != null ||
                        onEditQuestion != null ||
                        onDeleteQuestion != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: dividerColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.edit_note_rounded, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  '题目编辑管理',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                if (onCreateQuestion != null)
                                  OutlinedButton.icon(
                                    onPressed: onCreateQuestion,
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                    label: const Text('新建题目'),
                                  ),
                                if (onEditQuestion != null &&
                                    currentQuestion != null)
                                  OutlinedButton.icon(
                                    onPressed: onEditQuestion,
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 17,
                                    ),
                                    label: const Text('编辑本题'),
                                  ),
                                if (onDeleteQuestion != null &&
                                    currentQuestion != null)
                                  OutlinedButton.icon(
                                    onPressed: onDeleteQuestion,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.errorCoral,
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('删除本题'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
