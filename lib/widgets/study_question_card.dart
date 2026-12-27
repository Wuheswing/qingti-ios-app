import 'package:flutter/material.dart';

import '../models/question.dart';
import '../theme/app_theme.dart';

class QuizAttemptState {
  final List<String> selectedOptions;
  final bool isSubmitted;
  final bool isRevealed;
  final String draftText;
  final MasteryStatus? ratedMastery;

  const QuizAttemptState({
    this.selectedOptions = const [],
    this.isSubmitted = false,
    this.isRevealed = false,
    this.draftText = '',
    this.ratedMastery,
  });

  QuizAttemptState copyWith({
    List<String>? selectedOptions,
    bool? isSubmitted,
    bool? isRevealed,
    String? draftText,
    MasteryStatus? ratedMastery,
  }) {
    return QuizAttemptState(
      selectedOptions: selectedOptions ?? this.selectedOptions,
      isSubmitted: isSubmitted ?? this.isSubmitted,
      isRevealed: isRevealed ?? this.isRevealed,
      draftText: draftText ?? this.draftText,
      ratedMastery: ratedMastery ?? this.ratedMastery,
    );
  }
}

class StudyQuestionCard extends StatefulWidget {
  final Question question;
  final bool isMemorizeMode;
  final bool isAnswerMasked;
  final QuizAttemptState quizState;
  final VoidCallback onToggleTempReveal;
  final ValueChanged<String> onTapObjectiveOption;
  final VoidCallback onSubmitMultipleChoice;
  final VoidCallback onRevealSubjectiveAnswer;
  final ValueChanged<String> onDraftTextChanged;
  final ValueChanged<MasteryStatus> onSelfRateMastery;
  final VoidCallback onResetQuizAttempt;
  final VoidCallback onOpenWebSearch;
  final VoidCallback onEditNote;

  const StudyQuestionCard({
    super.key,
    required this.question,
    required this.isMemorizeMode,
    required this.isAnswerMasked,
    required this.quizState,
    required this.onToggleTempReveal,
    required this.onTapObjectiveOption,
    required this.onSubmitMultipleChoice,
    required this.onRevealSubjectiveAnswer,
    required this.onDraftTextChanged,
    required this.onSelfRateMastery,
    required this.onResetQuizAttempt,
    required this.onOpenWebSearch,
    required this.onEditNote,
  });

  @override
  State<StudyQuestionCard> createState() => _StudyQuestionCardState();
}

class _StudyQuestionCardState extends State<StudyQuestionCard> {
  late final TextEditingController _draftCtrl;

  @override
  void initState() {
    super.initState();
    _draftCtrl = TextEditingController(text: widget.quizState.draftText);
  }

  @override
  void didUpdateWidget(covariant StudyQuestionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question.id != widget.question.id ||
        (widget.quizState.draftText != _draftCtrl.text &&
            widget.quizState.draftText.isEmpty &&
            !widget.quizState.isRevealed)) {
      _draftCtrl.text = widget.quizState.draftText;
    }
  }

  @override
  void dispose() {
    _draftCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryGreen =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
    final badgeGreen =
        isDark ? AppColors.darkBadgeGreen : AppColors.primaryGreen;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SelectionArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Question Type Pill + Bold Stem
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3.5, right: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeGreen,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          q.type.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        q.stem,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 19.5,
                          fontWeight: FontWeight.w700,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Mode-specific interactive / memorize content
                if (widget.isMemorizeMode)
                  _buildMemorizeContent(context, isDark, primaryGreen)
                else
                  _buildQuizContent(context, isDark, primaryGreen),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemorizeContent(
    BuildContext context,
    bool isDark,
    Color primaryGreen,
  ) {
    final q = widget.question;
    final masked = widget.isAnswerMasked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (q.type.isObjective && q.options.isNotEmpty) ...[
          for (final opt in q.options)
            _buildOptionTile(
              option: opt,
              isDark: isDark,
              primaryGreen: primaryGreen,
              highlightCorrect: !masked &&
                  q.correctOptionLabels
                      .map((e) => e.toUpperCase())
                      .contains(opt.label.toUpperCase()),
              highlightWrong: false,
              isSelected: false,
              onTap: masked ? widget.onToggleTempReveal : null,
            ),
          const SizedBox(height: 14),
        ],
        if (masked)
          _buildMaskedAnswerOverlay(isDark, primaryGreen)
        else ...[
          _buildReferenceAnswerCard(
            isDark: isDark,
            primaryGreen: primaryGreen,
            title: '参考答案',
            showRemaskAction: true,
          ),
          const SizedBox(height: 14),
          _buildUserNoteAndQuickChips(isDark, primaryGreen),
        ],
      ],
    );
  }

  Widget _buildQuizContent(
    BuildContext context,
    bool isDark,
    Color primaryGreen,
  ) {
    final q = widget.question;
    final state = widget.quizState;

    if (q.type.isObjective) {
      final correctSet =
          q.correctOptionLabels.map((e) => e.toUpperCase()).toSet();
      final selectedSet =
          state.selectedOptions.map((e) => e.toUpperCase()).toSet();
      final isCorrect = q.checkObjectiveAnswer(state.selectedOptions);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final opt in q.options)
            _buildOptionTile(
              option: opt,
              isDark: isDark,
              primaryGreen: primaryGreen,
              highlightCorrect: state.isSubmitted &&
                  correctSet.contains(opt.label.toUpperCase()),
              highlightWrong: state.isSubmitted &&
                  selectedSet.contains(opt.label.toUpperCase()) &&
                  !correctSet.contains(opt.label.toUpperCase()),
              isSelected: !state.isSubmitted &&
                  selectedSet.contains(opt.label.toUpperCase()),
              onTap: state.isSubmitted
                  ? null
                  : () => widget.onTapObjectiveOption(opt.label),
            ),
          if (q.type == QuestionType.multipleChoice && !state.isSubmitted) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: state.selectedOptions.isEmpty
                  ? null
                  : widget.onSubmitMultipleChoice,
              style: FilledButton.styleFrom(
                backgroundColor: primaryGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
              label: const Text(
                '提交答案',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          if (state.isSubmitted) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isCorrect
                    ? (isDark
                        ? AppColors.darkAnswerCard
                        : AppColors.answerCardMint)
                    : (isDark
                        ? AppColors.errorCoral.withValues(alpha: 0.18)
                        : AppColors.errorSoft),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    isCorrect
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    color: isCorrect ? primaryGreen : AppColors.errorCoral,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isCorrect
                          ? '回答正确！正确答案：${q.correctOptionLabels.join('、')}'
                          : '回答错误（已记入错题）· 正确答案：${q.correctOptionLabels.join('、')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isCorrect ? primaryGreen : AppColors.errorCoral,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onResetQuizAttempt,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('重做'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _buildReferenceAnswerCard(
              isDark: isDark,
              primaryGreen: primaryGreen,
              title: '参考答案与解析',
              showRemaskAction: false,
            ),
            const SizedBox(height: 14),
            _buildUserNoteAndQuickChips(isDark, primaryGreen),
          ],
        ],
      );
    }

    // Subjective Question (思考题 / 简答题 / 填空题 / 名词解释)
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? AppColors.darkDivider : AppColors.divider,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: TextField(
            controller: _draftCtrl,
            minLines: 2,
            maxLines: 5,
            onChanged: widget.onDraftTextChanged,
            decoration: InputDecoration(
              hintText: '写下你的作答思路（可选）…',
              hintStyle: TextStyle(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textMuted,
              ),
              border: InputBorder.none,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (!state.isRevealed)
          FilledButton.icon(
            onPressed: widget.onRevealSubjectiveAnswer,
            style: FilledButton.styleFrom(
              backgroundColor: primaryGreen,
              foregroundColor: isDark ? AppColors.darkBackground : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
            label: const Text(
              '查看参考答案',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          )
        else ...[
          _buildReferenceAnswerCard(
            isDark: isDark,
            primaryGreen: primaryGreen,
            title: '参考答案',
            showRemaskAction: false,
          ),
          const SizedBox(height: 16),
          _buildSelfEvaluationBar(isDark, primaryGreen, state.ratedMastery),
          const SizedBox(height: 14),
          _buildUserNoteAndQuickChips(isDark, primaryGreen),
        ],
      ],
    );
  }

  Widget _buildOptionTile({
    required QuestionOption option,
    required bool isDark,
    required Color primaryGreen,
    required bool highlightCorrect,
    required bool highlightWrong,
    required bool isSelected,
    VoidCallback? onTap,
  }) {
    Color bgColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    Color borderColor = isDark ? AppColors.darkDivider : AppColors.divider;
    Color badgeBg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    Color badgeFg = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    Widget? trailingIcon;

    if (highlightCorrect) {
      bgColor = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
      borderColor = primaryGreen;
      badgeBg = primaryGreen;
      badgeFg = isDark ? AppColors.darkBackground : Colors.white;
      trailingIcon = Icon(
        Icons.check_circle_rounded,
        color: primaryGreen,
        size: 21,
      );
    } else if (highlightWrong) {
      bgColor = isDark
          ? AppColors.errorCoral.withValues(alpha: 0.18)
          : AppColors.errorSoft;
      borderColor = AppColors.errorCoral;
      badgeBg = AppColors.errorCoral;
      badgeFg = Colors.white;
      trailingIcon = const Icon(
        Icons.cancel_rounded,
        color: AppColors.errorCoral,
        size: 21,
      );
    } else if (isSelected) {
      bgColor = isDark
          ? primaryGreen.withValues(alpha: 0.15)
          : AppColors.answerCardMint.withValues(alpha: 0.65);
      borderColor = primaryGreen;
      badgeBg = primaryGreen;
      badgeFg = isDark ? AppColors.darkBackground : Colors.white;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: (highlightCorrect || highlightWrong || isSelected)
                    ? 1.6
                    : 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: borderColor,
                    ),
                  ),
                  child: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2.5),
                    child: Text(
                      option.text,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.45,
                        fontWeight:
                            highlightCorrect ? FontWeight.w600 : FontWeight.w400,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: trailingIcon,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMaskedAnswerOverlay(bool isDark, Color primaryGreen) {
    return Material(
      color: isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: widget.onToggleTempReveal,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? AppColors.darkAnswerBorder
                  : AppColors.answerCardBorder,
            ),
          ),
          child: Column(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 32,
                color: primaryGreen,
              ),
              const SizedBox(height: 10),
              Text(
                '点击揭晓答案',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: primaryGreen,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '已开启遮挡背题（挖空回忆），也可按空格键揭晓',
                textAlign: TextAlign.center,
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
      ),
    );
  }

  Widget _buildReferenceAnswerCard({
    required bool isDark,
    required Color primaryGreen,
    required String title,
    required bool showRemaskAction,
  }) {
    final q = widget.question;
    final points = q.effectiveAnswerPoints;
    final cardBg = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
    final headingColor =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final bodyColor = isDark
        ? AppColors.darkTextPrimary.withValues(alpha: 0.92)
        : const Color(0xFF282E34);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: isDark
            ? Border.all(color: AppColors.darkAnswerBorder)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: headingColor,
                    height: 1.3,
                  ),
                ),
              ),
              if (showRemaskAction && !widget.isAnswerMasked)
                InkWell(
                  onTap: widget.onToggleTempReveal,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (points.isNotEmpty)
            for (var i = 0; i < points.length; i++) ...[
              Text(
                points[i].title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: headingColor,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                points[i].detail,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w400,
                  color: bodyColor,
                  height: 1.6,
                ),
              ),
              if (i < points.length - 1) const SizedBox(height: 18),
            ]
          else
            Text(
              q.displayAnswerSummary,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w500,
                color: bodyColor,
                height: 1.6,
              ),
            ),
          if (q.explanation.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            Divider(
              height: 1,
              color: isDark
                  ? AppColors.darkAnswerBorder
                  : AppColors.answerCardBorder,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  Icons.tips_and_updates_outlined,
                  size: 16,
                  color: primaryGreen,
                ),
                const SizedBox(width: 6),
                Text(
                  '解析与助记',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              q.explanation.trim(),
              style: TextStyle(
                fontSize: 15,
                color: bodyColor,
                height: 1.55,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSelfEvaluationBar(
    bool isDark,
    Color primaryGreen,
    MasteryStatus? currentRated,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '自评掌握度',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
              if (currentRated != null)
                Text(
                  '已记录：${currentRated.label}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: primaryGreen,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _SelfRateButton(
                label: '没记住（记入错题）',
                icon: Icons.close_rounded,
                color: AppColors.errorCoral,
                isSelected: currentRated == MasteryStatus.wrong,
                onTap: () => widget.onSelfRateMastery(MasteryStatus.wrong),
              ),
              _SelfRateButton(
                label: '有点模糊',
                icon: Icons.help_outline_rounded,
                color: AppColors.warningAmber,
                isSelected: currentRated == MasteryStatus.learning,
                onTap: () => widget.onSelfRateMastery(MasteryStatus.learning),
              ),
              _SelfRateButton(
                label: '已掌握',
                icon: Icons.check_rounded,
                color: primaryGreen,
                isSelected: currentRated == MasteryStatus.mastered,
                onTap: () => widget.onSelfRateMastery(MasteryStatus.mastered),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUserNoteAndQuickChips(bool isDark, Color primaryGreen) {
    final note = widget.question.userNote.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (note.isNotEmpty) ...[
          InkWell(
            onTap: widget.onEditNote,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.warningAmber.withValues(alpha: 0.14)
                    : AppColors.warningSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.warningAmber.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 16,
                        color: AppColors.warningAmber,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '个人笔记',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warningAmber,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: AppColors.warningAmber,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: Icon(
                Icons.travel_explore_rounded,
                size: 17,
                color: primaryGreen,
              ),
              label: const Text('联网查解析'),
              onPressed: widget.onOpenWebSearch,
            ),
            ActionChip(
              avatar: Icon(
                Icons.edit_note_rounded,
                size: 18,
                color: primaryGreen,
              ),
              label: Text(note.isEmpty ? '添加个人笔记' : '编辑个人笔记'),
              onPressed: widget.onEditNote,
            ),
          ],
        ),
      ],
    );
  }
}

class _SelfRateButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _SelfRateButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? color : color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: color.withValues(alpha: isSelected ? 1.0 : 0.45),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : color,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
