import 'package:flutter/material.dart';

import '../models/question.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'study_screen.dart';

class ReviewHubScreen extends StatefulWidget {
  final AppStateController appState;

  const ReviewHubScreen({
    super.key,
    required this.appState,
  });

  @override
  State<ReviewHubScreen> createState() => _ReviewHubScreenState();
}

class _ReviewHubScreenState extends State<ReviewHubScreen> {
  bool _showFavoritesTab = false;
  String? _filterDeckId;

  void _launchPractice({
    required List<Question> questions,
    required bool memorizeMode,
    required String title,
    int initialIndex = 0,
  }) {
    if (questions.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudyScreen(
          appState: widget.appState,
          customQuestionIds: questions.map((q) => q.id).toList(),
          customTitle: title,
          initialIndex: initialIndex,
          initialMemorizeMode: memorizeMode,
        ),
      ),
    );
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

        final allWrongs = widget.appState.allWrongQuestions;
        final allFavs = widget.appState.allFavoriteQuestions;
        final deckTitles = <String, String>{
          for (final d in widget.appState.decks) d.id: d.title,
        };

        final activePool = _showFavoritesTab ? allFavs : allWrongs;
        final filteredItems = _filterDeckId == null
            ? activePool
            : activePool.where((q) => q.deckId == _filterDeckId).toList();

        return Scaffold(
          backgroundColor:
              isDark ? AppColors.darkBackground : AppColors.lightBackground,
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '错题与收藏',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Segmented Control
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: surfaceColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: dividerColor),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _SegmentTabButton(
                                    label: '错题本 (${allWrongs.length})',
                                    icon: Icons.error_outline_rounded,
                                    isSelected: !_showFavoritesTab,
                                    activeColor: primaryGreen,
                                    isDark: isDark,
                                    onTap: () => setState(
                                      () => _showFavoritesTab = false,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _SegmentTabButton(
                                    label: '收藏夹 (${allFavs.length})',
                                    icon: Icons.star_outline_rounded,
                                    isSelected: _showFavoritesTab,
                                    activeColor: primaryGreen,
                                    isDark: isDark,
                                    onTap: () => setState(
                                      () => _showFavoritesTab = true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.appState.decks.length > 1) ...[
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ChoiceChip(
                                    label: const Text('全部题库'),
                                    selected: _filterDeckId == null,
                                    onSelected: (_) =>
                                        setState(() => _filterDeckId = null),
                                  ),
                                  const SizedBox(width: 8),
                                  for (final d in widget.appState.decks)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(d.title),
                                        selected: _filterDeckId == d.id,
                                        onSelected: (_) => setState(
                                          () => _filterDeckId = d.id,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          if (filteredItems.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkAnswerCard
                                    : AppColors.answerCardMint,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 10,
                                children: [
                                  Text(
                                    _showFavoritesTab
                                        ? '共收藏 ${filteredItems.length} 道重点题目'
                                        : '共 ${filteredItems.length} 道待攻克错题',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppColors.darkTextPrimary
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _launchPractice(
                                          questions: filteredItems,
                                          memorizeMode: true,
                                          title: _showFavoritesTab
                                              ? '收藏夹专项背题'
                                              : '错题本专项背题',
                                        ),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: primaryGreen,
                                          foregroundColor: isDark
                                              ? AppColors.darkBackground
                                              : Colors.white,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: const Icon(
                                          Icons.menu_book_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('一键专项背题'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _launchPractice(
                                          questions: filteredItems,
                                          memorizeMode: false,
                                          title: _showFavoritesTab
                                              ? '收藏夹专项答题'
                                              : '错题重刷',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: primaryGreen,
                                          side: BorderSide(color: primaryGreen),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: const Icon(
                                          Icons.replay_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _showFavoritesTab
                                              ? '专项答题自测'
                                              : '错题重刷（答题模式）',
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: filteredItems.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _showFavoritesTab
                                          ? Icons.star_border_rounded
                                          : Icons.verified_outlined,
                                      size: 56,
                                      color: primaryGreen.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _showFavoritesTab
                                          ? '还没有收藏任何题目'
                                          : '太棒了，当前没有待复习错题！',
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _showFavoritesTab
                                          ? '在背题或答题界面点击底部「收藏」即可收录重点考点'
                                          : '答题模式中答错或自评「没记住」的题目会自动归入错题本',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                              itemCount: filteredItems.length,
                              itemBuilder: (context, index) {
                                final q = filteredItems[index];
                                final deckName =
                                    deckTitles[q.deckId] ?? '未知题库';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Material(
                                    color: surfaceColor,
                                    borderRadius: BorderRadius.circular(16),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () => _launchPractice(
                                        questions: filteredItems,
                                        memorizeMode: true,
                                        title: _showFavoritesTab
                                            ? '收藏夹专项背题'
                                            : '错题本专项背题',
                                        initialIndex: index,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: dividerColor,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 2.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isDark
                                                        ? AppColors
                                                            .darkBadgeGreen
                                                        : AppColors
                                                            .primaryGreen,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    q.type.label,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    '$deckName · ${q.chapter}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      color: isDark
                                                          ? AppColors
                                                              .darkTextSecondary
                                                          : AppColors
                                                              .textSecondary,
                                                    ),
                                                  ),
                                                ),
                                                if (q.wrongCount > 0)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          right: 4,
                                                        ),
                                                    child: Text(
                                                      '错 ${q.wrongCount} 次',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: AppColors
                                                            .errorCoral,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                IconButton(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  icon: Icon(
                                                    q.isFavorite
                                                        ? Icons.star_rounded
                                                        : Icons
                                                            .star_border_rounded,
                                                    color: q.isFavorite
                                                        ? AppColors.warningAmber
                                                        : null,
                                                    size: 21,
                                                  ),
                                                  tooltip: q.isFavorite
                                                      ? '取消收藏'
                                                      : '收藏',
                                                  onPressed: () => widget
                                                      .appState
                                                      .toggleFavorite(q),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              q.stem,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                                height: 1.45,
                                                color: isDark
                                                    ? AppColors.darkTextPrimary
                                                    : AppColors.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              q.displayAnswerSummary.replaceAll(
                                                '\n',
                                                '  ',
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                color: isDark
                                                    ? AppColors
                                                        .darkTextSecondary
                                                    : AppColors.textSecondary,
                                              ),
                                            ),
                                            if (!_showFavoritesTab) ...[
                                              const SizedBox(height: 8),
                                              Align(
                                                alignment:
                                                    Alignment.centerRight,
                                                child: TextButton.icon(
                                                  onPressed: () => widget
                                                      .appState
                                                      .recordAnswer(
                                                        question: q,
                                                        mastery: MasteryStatus
                                                            .mastered,
                                                      ),
                                                  style: TextButton.styleFrom(
                                                    foregroundColor:
                                                        primaryGreen,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  icon: const Icon(
                                                    Icons
                                                        .check_circle_outline_rounded,
                                                    size: 16,
                                                  ),
                                                  label: const Text(
                                                    '标为已掌握（移出错题）',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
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

class _SegmentTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeColor;
  final bool isDark;
  final VoidCallback onTap;

  const _SegmentTabButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: isSelected
                  ? (isDark ? AppColors.darkBackground : Colors.white)
                  : (isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? (isDark ? AppColors.darkBackground : Colors.white)
                      : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
