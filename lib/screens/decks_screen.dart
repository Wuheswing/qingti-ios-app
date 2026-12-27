import 'package:flutter/material.dart';

import '../models/deck.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/study_question_editor_dialog.dart';
import 'study_screen.dart';

class DecksScreen extends StatefulWidget {
  final AppStateController appState;
  final ValueChanged<int>? onSwitchTab;

  const DecksScreen({
    super.key,
    required this.appState,
    this.onSwitchTab,
  });

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _selectedCategory;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openDeckStudy(StudyDeck deck, {bool? forceMemorizeMode}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudyScreen(
          appState: widget.appState,
          deckId: deck.id,
          initialIndex: deck.lastQuestionIndex,
          initialMemorizeMode: forceMemorizeMode ?? deck.preferMemorizeMode,
        ),
      ),
    );
  }

  Future<void> _showDeckFormDialog({StudyDeck? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final subtitleCtrl = TextEditingController(text: existing?.subtitle ?? '');
    final categoryCtrl = TextEditingController(
      text: existing?.category ?? '专业课程',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? '新建空白题库' : '编辑题库信息'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '题库名称 *',
                  hintText: '例如：药理学期末核心考点',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: categoryCtrl,
                decoration: const InputDecoration(
                  labelText: '分类标签',
                  hintText: '例如：专业课程 / 考研 / 执业药师',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: subtitleCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '题库简介（可选）',
                  hintText: '简要说明章节范围或备考重点...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: Text(existing == null ? '创建' : '保存'),
          ),
        ],
      ),
    );

    final title = titleCtrl.text.trim();
    final category = categoryCtrl.text.trim().isEmpty
        ? '我的题库'
        : categoryCtrl.text.trim();
    final subtitle = subtitleCtrl.text.trim();

    titleCtrl.dispose();
    subtitleCtrl.dispose();
    categoryCtrl.dispose();

    if (confirmed != true || title.isEmpty) return;

    if (existing == null) {
      final now = DateTime.now();
      final newDeck = StudyDeck(
        id: 'deck_${now.microsecondsSinceEpoch}',
        title: title,
        subtitle: subtitle,
        category: category,
        createdAt: now,
        updatedAt: now,
      );
      await widget.appState.addDeck(newDeck);
    } else {
      await widget.appState.updateDeckMeta(
        deckId: existing.id,
        title: title,
        subtitle: subtitle,
        category: category,
      );
    }
  }

  Future<void> _confirmDeleteDeck(StudyDeck deck) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除题库'),
        content: Text('确定删除《${deck.title}》（共 ${deck.questions.length} 题）吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorCoral,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.appState.deleteDeck(deck.id);
    }
  }

  Future<void> _quickAddQuestion(StudyDeck deck) async {
    final created = await showStudyQuestionEditorDialog(
      context: context,
      deckId: deck.id,
      suggestedChapters: deck.chapters,
    );
    if (created != null) {
      await widget.appState.appendQuestionsToDeck(deck.id, [created]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryGreen =
            isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
        final surfaceColor =
            isDark ? AppColors.darkSurface : AppColors.lightSurface;
        final dividerColor =
            isDark ? AppColors.darkDivider : AppColors.divider;

        final allDecks = widget.appState.decks;
        final totalQuestions =
            allDecks.fold<int>(0, (sum, d) => sum + d.questions.length);
        final totalMastered =
            allDecks.fold<int>(0, (sum, d) => sum + d.masteredCount);
        final totalWrong = widget.appState.allWrongQuestions.length;
        final totalFavorites = widget.appState.allFavoriteQuestions.length;

        final categories = <String>{
          for (final d in allDecks)
            if (d.category.trim().isNotEmpty) d.category.trim(),
        }.toList();

        final filteredDecks = allDecks.where((deck) {
          if (_selectedCategory != null &&
              deck.category.trim() != _selectedCategory) {
            return false;
          }
          final q = _query.trim().toLowerCase();
          if (q.isEmpty) return true;
          if (deck.title.toLowerCase().contains(q) ||
              deck.subtitle.toLowerCase().contains(q) ||
              deck.category.toLowerCase().contains(q)) {
            return true;
          }
          return deck.questions.any(
            (item) =>
                item.stem.toLowerCase().contains(q) ||
                item.chapter.toLowerCase().contains(q),
          );
        }).toList();

        return Scaffold(
          backgroundColor:
              isDark ? AppColors.darkBackground : AppColors.lightBackground,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final int columnCount = width >= 980
                    ? 3
                    : (width >= 620 ? 2 : 1);

                final rows = <List<StudyDeck>>[];
                for (var i = 0; i < filteredDecks.length; i += columnCount) {
                  rows.add(
                    filteredDecks.sublist(
                      i,
                      (i + columnCount).clamp(0, filteredDecks.length),
                    ),
                  );
                }

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    width >= 768 ? 28 : 18,
                    16,
                    width >= 768 ? 28 : 18,
                    32,
                  ),
                  children: [
                    // 1. Header Bar
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primaryGreen,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '轻题',
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.darkBackground
                                          : Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '我的题库',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AppColors.darkTextPrimary
                                        : AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '护眼沉浸背题 · 智能答题自测 · 多端自适应',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (widget.onSwitchTab != null)
                              OutlinedButton.icon(
                                onPressed: () => widget.onSwitchTab!(1),
                                icon: const Icon(
                                  Icons.upload_file_rounded,
                                  size: 18,
                                ),
                                label: const Text('导入题库'),
                              ),
                            FilledButton.icon(
                              onPressed: () => _showDeckFormDialog(),
                              style: FilledButton.styleFrom(
                                backgroundColor: primaryGreen,
                                foregroundColor: isDark
                                    ? AppColors.darkBackground
                                    : Colors.white,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 19),
                              label: const Text('新建题库'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 2. Top Learning Overview Stats Card
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkAnswerCard
                            : AppColors.answerCardMint,
                        borderRadius: BorderRadius.circular(18),
                        border: isDark
                            ? Border.all(color: AppColors.darkAnswerBorder)
                            : null,
                      ),
                      child: LayoutBuilder(
                        builder: (context, cardConstraints) {
                          final statItems = [
                            _OverviewStatItem(
                              label: '总题数',
                              value: '$totalQuestions',
                              icon: Icons.library_books_outlined,
                              color: primaryGreen,
                              isDark: isDark,
                            ),
                            _OverviewStatItem(
                              label: '已掌握',
                              value: '$totalMastered',
                              icon: Icons.check_circle_outline_rounded,
                              color: primaryGreen,
                              isDark: isDark,
                            ),
                            _OverviewStatItem(
                              label: '待复习错题',
                              value: '$totalWrong',
                              icon: Icons.error_outline_rounded,
                              color: totalWrong > 0
                                  ? AppColors.errorCoral
                                  : primaryGreen,
                              isDark: isDark,
                              onTap: widget.onSwitchTab == null
                                  ? null
                                  : () => widget.onSwitchTab!(3),
                            ),
                            _OverviewStatItem(
                              label: '收藏数',
                              value: '$totalFavorites',
                              icon: Icons.star_outline_rounded,
                              color: AppColors.warningAmber,
                              isDark: isDark,
                              onTap: widget.onSwitchTab == null
                                  ? null
                                  : () => widget.onSwitchTab!(3),
                            ),
                          ];

                          if (cardConstraints.maxWidth < 460) {
                            return Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: statItems[0]),
                                    const SizedBox(width: 12),
                                    Expanded(child: statItems[1]),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(child: statItems[2]),
                                    const SizedBox(width: 12),
                                    Expanded(child: statItems[3]),
                                  ],
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              for (var i = 0; i < statItems.length; i++) ...[
                                Expanded(child: statItems[i]),
                                if (i < statItems.length - 1)
                                  const SizedBox(width: 12),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Search & Category Filter Bar
                    Container(
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: dividerColor),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          icon: Icon(
                            Icons.search_rounded,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          hintText: '搜索题库名称、章节或题目关键词…',
                          border: InputBorder.none,
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                      ),
                    ),
                    if (categories.length > 1) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('全部'),
                            selected: _selectedCategory == null,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = null),
                          ),
                          for (final cat in categories)
                            ChoiceChip(
                              label: Text(cat),
                              selected: _selectedCategory == cat,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = cat),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),

                    // 4. Responsive Deck Grid (1 col iPhone, 2/3 cols iPad, auto-height safe)
                    if (filteredDecks.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 44,
                        ),
                        decoration: BoxDecoration(
                          color: surfaceColor,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: dividerColor),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.inbox_outlined,
                              size: 48,
                              color: primaryGreen.withValues(alpha: 0.6),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              allDecks.isEmpty
                                  ? '暂无题库，立即创建或恢复示例题库'
                                  : '没有找到匹配的题库',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                if (allDecks.isEmpty)
                                  OutlinedButton.icon(
                                    onPressed: widget.appState.restoreSampleDeck,
                                    icon: const Icon(Icons.restore_rounded),
                                    label: const Text('恢复内置示例题库'),
                                  ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: primaryGreen,
                                  ),
                                  onPressed: () => _showDeckFormDialog(),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('新建题库'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      for (final rowDecks in rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var col = 0; col < columnCount; col++) ...[
                                Expanded(
                                  child: col < rowDecks.length
                                      ? _DeckCard(
                                          deck: rowDecks[col],
                                          isDark: isDark,
                                          primaryGreen: primaryGreen,
                                          onTapCard: () =>
                                              _openDeckStudy(rowDecks[col]),
                                          onMemorize: () => _openDeckStudy(
                                            rowDecks[col],
                                            forceMemorizeMode: true,
                                          ),
                                          onQuiz: () => _openDeckStudy(
                                            rowDecks[col],
                                            forceMemorizeMode: false,
                                          ),
                                          onAddQuestion: () =>
                                              _quickAddQuestion(rowDecks[col]),
                                          onEditMeta: () => _showDeckFormDialog(
                                            existing: rowDecks[col],
                                          ),
                                          onResetProgress: () => widget.appState
                                              .resetDeckProgress(
                                                rowDecks[col].id,
                                              ),
                                          onDelete: () =>
                                              _confirmDeleteDeck(rowDecks[col]),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                if (col < columnCount - 1)
                                  const SizedBox(width: 16),
                              ],
                            ],
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _OverviewStatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool isDark;
  final VoidCallback? onTap;

  const _OverviewStatItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.textPrimary,
                    height: 1.15,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return child;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: child,
    );
  }
}

class _DeckCard extends StatelessWidget {
  final StudyDeck deck;
  final bool isDark;
  final Color primaryGreen;
  final VoidCallback onTapCard;
  final VoidCallback onMemorize;
  final VoidCallback onQuiz;
  final VoidCallback onAddQuestion;
  final VoidCallback onEditMeta;
  final VoidCallback onResetProgress;
  final VoidCallback onDelete;

  const _DeckCard({
    required this.deck,
    required this.isDark,
    required this.primaryGreen,
    required this.onTapCard,
    required this.onMemorize,
    required this.onQuiz,
    required this.onAddQuestion,
    required this.onEditMeta,
    required this.onResetProgress,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final surfaceColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final dividerColor = isDark ? AppColors.darkDivider : AppColors.divider;
    final total = deck.questions.length;
    final lastNum = total == 0
        ? 0
        : (deck.lastQuestionIndex + 1).clamp(1, total);
    final progressValue = total == 0
        ? 0.0
        : (deck.masteredCount > 0
            ? deck.masteryRatio
            : (lastNum / total).clamp(0.0, 1.0));

    return Material(
      color: surfaceColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTapCard,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkAnswerCard
                          : AppColors.answerCardMint,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      deck.category.trim().isEmpty ? '我的题库' : deck.category,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primaryGreen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      total == 0 ? '空白题库' : '上次背到第 $lastNum / $total 题',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 20,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                    onSelected: (action) {
                      switch (action) {
                        case 'add':
                          onAddQuestion();
                        case 'edit':
                          onEditMeta();
                        case 'reset':
                          onResetProgress();
                        case 'delete':
                          onDelete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'add',
                        child: Text('添加新题目'),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('重命名 / 编辑简介'),
                      ),
                      PopupMenuItem(
                        value: 'reset',
                        child: Text('重置学习进度'),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          '删除题库',
                          style: TextStyle(color: AppColors.errorCoral),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                deck.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.textPrimary,
                  height: 1.35,
                ),
              ),
              if (deck.subtitle.trim().isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  deck.subtitle.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 5,
                  backgroundColor:
                      isDark ? AppColors.darkDivider : const Color(0xFFE7E6E0),
                  valueColor: AlwaysStoppedAnimation<Color>(primaryGreen),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '共 $total 题',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '已掌握 ${deck.masteredCount}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: primaryGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (deck.wrongCount > 0)
                    Text(
                      '错题 ${deck.wrongCount}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.errorCoral,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (deck.favoriteCount > 0)
                    Text(
                      '收藏 ${deck.favoriteCount}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.warningAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: onMemorize,
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryGreen,
                      foregroundColor:
                          isDark ? AppColors.darkBackground : Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_rounded, size: 16),
                    label: const Text('继续背题'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onQuiz,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryGreen,
                      side: BorderSide(color: primaryGreen.withValues(alpha: 0.55)),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.quiz_outlined, size: 16),
                    label: const Text('开始答题'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
