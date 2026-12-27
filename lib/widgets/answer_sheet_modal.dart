import 'package:flutter/material.dart';

import '../models/question.dart';
import '../theme/app_theme.dart';

Future<void> showAnswerSheetModal({
  required BuildContext context,
  required List<Question> questions,
  required int currentIndex,
  required ValueChanged<int> onSelectQuestion,
  Future<void> Function()? onResetProgress,
  String title = '答题卡',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => AnswerSheetModal(
      questions: questions,
      currentIndex: currentIndex,
      title: title,
      onSelectQuestion: (index) {
        Navigator.of(ctx).pop();
        onSelectQuestion(index);
      },
      onResetProgress: onResetProgress == null
          ? null
          : () async {
              final confirmed = await showDialog<bool>(
                context: ctx,
                builder: (dCtx) => AlertDialog(
                  title: const Text('重置学习进度'),
                  content: const Text('确定将该题库所有题目的掌握状态重置为「未学」吗？（收藏与个人笔记会保留）'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dCtx).pop(false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.errorCoral,
                      ),
                      onPressed: () => Navigator.of(dCtx).pop(true),
                      child: const Text('确认重置'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await onResetProgress();
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              }
            },
    ),
  );
}

class AnswerSheetModal extends StatelessWidget {
  final List<Question> questions;
  final int currentIndex;
  final String title;
  final ValueChanged<int> onSelectQuestion;
  final Future<void> Function()? onResetProgress;

  const AnswerSheetModal({
    super.key,
    required this.questions,
    required this.currentIndex,
    required this.onSelectQuestion,
    this.onResetProgress,
    this.title = '答题卡',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkSurface : AppColors.lightBackground;
    final primaryGreen =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
    final dividerColor = isDark ? AppColors.darkDivider : AppColors.divider;

    int masteredCount = 0;
    int wrongCount = 0;
    int fuzzyCount = 0;
    int unseenCount = 0;
    int favCount = 0;

    final chapterOrder = <String>[];
    final groupedIndices = <String, List<int>>{};

    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      switch (q.mastery) {
        case MasteryStatus.mastered:
          masteredCount++;
        case MasteryStatus.wrong:
          wrongCount++;
        case MasteryStatus.learning:
          fuzzyCount++;
        case MasteryStatus.unseen:
          unseenCount++;
      }
      if (q.isFavorite) favCount++;

      final chapter =
          q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim();
      if (!groupedIndices.containsKey(chapter)) {
        chapterOrder.add(chapter);
        groupedIndices[chapter] = [];
      }
      groupedIndices[chapter]!.add(i);
    }

    return FractionallySizedBox(
      heightFactor: 0.82,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Material(
          color: bgColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '共 ${questions.length} 题',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onResetProgress != null && questions.isNotEmpty)
                      TextButton.icon(
                        onPressed: onResetProgress,
                        icon: const Icon(Icons.restart_alt_rounded, size: 17),
                        label: const Text('重置进度'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.errorCoral,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      tooltip: '关闭',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              // Legend stats bar
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _LegendItem(
                      color: primaryGreen,
                      label: '已掌握 $masteredCount',
                      isDark: isDark,
                    ),
                    _LegendItem(
                      color: AppColors.errorCoral,
                      label: '错题 $wrongCount',
                      isDark: isDark,
                    ),
                    _LegendItem(
                      color: AppColors.warningAmber,
                      label: '模糊 $fuzzyCount',
                      isDark: isDark,
                    ),
                    _LegendItem(
                      color: isDark
                          ? AppColors.darkDivider
                          : const Color(0xFFD5D7D2),
                      label: '未学 $unseenCount',
                      isDark: isDark,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: AppColors.warningAmber,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '收藏 $favCount',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: dividerColor),
              // Chapter-grouped grid
              Expanded(
                child: questions.isEmpty
                    ? Center(
                        child: Text(
                          '当前范围暂无题目',
                          style: TextStyle(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                        itemCount: chapterOrder.length,
                        itemBuilder: (context, sectionIdx) {
                          final chapterName = chapterOrder[sectionIdx];
                          final indices = groupedIndices[chapterName]!;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 4,
                                      height: 15,
                                      decoration: BoxDecoration(
                                        color: primaryGreen,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '$chapterName（${indices.length}）',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: isDark
                                              ? AppColors.darkTextPrimary
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final idx in indices)
                                      _QuestionNumberCell(
                                        number: idx + 1,
                                        question: questions[idx],
                                        isCurrent: idx == currentIndex,
                                        isDark: isDark,
                                        onTap: () => onSelectQuestion(idx),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool isDark;

  const _LegendItem({
    required this.color,
    required this.label,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color:
                isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _QuestionNumberCell extends StatelessWidget {
  final int number;
  final Question question;
  final bool isCurrent;
  final bool isDark;
  final VoidCallback onTap;

  const _QuestionNumberCell({
    required this.number,
    required this.question,
    required this.isCurrent,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primaryGreen =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;

    Color bgColor;
    Color textColor;
    Color borderColor;

    switch (question.mastery) {
      case MasteryStatus.mastered:
        bgColor = isDark
            ? AppColors.darkAnswerCard
            : AppColors.answerCardMint;
        textColor = primaryGreen;
        borderColor = primaryGreen.withValues(alpha: 0.45);
      case MasteryStatus.wrong:
        bgColor = isDark
            ? AppColors.errorCoral.withValues(alpha: 0.2)
            : AppColors.errorSoft;
        textColor = AppColors.errorCoral;
        borderColor = AppColors.errorCoral.withValues(alpha: 0.5);
      case MasteryStatus.learning:
        bgColor = isDark
            ? AppColors.warningAmber.withValues(alpha: 0.2)
            : AppColors.warningSoft;
        textColor = AppColors.warningAmber;
        borderColor = AppColors.warningAmber.withValues(alpha: 0.5);
      case MasteryStatus.unseen:
        bgColor = isDark ? AppColors.darkBackground : AppColors.lightSurface;
        textColor =
            isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
        borderColor = isDark ? AppColors.darkDivider : AppColors.divider;
    }

    if (isCurrent) {
      borderColor = primaryGreen;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: isCurrent ? 2.2 : 1.0,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                    color: isCurrent ? primaryGreen : textColor,
                  ),
                ),
              ),
            ),
          ),
          if (question.isFavorite)
            const Positioned(
              top: -3,
              right: -3,
              child: Icon(
                Icons.star_rounded,
                size: 15,
                color: AppColors.warningAmber,
              ),
            ),
        ],
      ),
    );
  }
}
