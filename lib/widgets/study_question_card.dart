import 'package:flutter/material.dart';

import '../models/question.dart';
import '../theme/app_theme.dart';

class QuizAttemptState {
  final List<String> selectedOptions;
  final bool isSubmitted;
  final bool isRevealed;
  final String draftText;
  final MasteryStatus? ratedMastery;
  final List<String> blankInputs;
  final List<bool> blankResults;

  const QuizAttemptState({
    this.selectedOptions = const [],
    this.isSubmitted = false,
    this.isRevealed = false,
    this.draftText = '',
    this.ratedMastery,
    this.blankInputs = const [],
    this.blankResults = const [],
  });

  QuizAttemptState copyWith({
    List<String>? selectedOptions,
    bool? isSubmitted,
    bool? isRevealed,
    String? draftText,
    MasteryStatus? ratedMastery,
    List<String>? blankInputs,
    List<bool>? blankResults,
  }) {
    return QuizAttemptState(
      selectedOptions: selectedOptions ?? this.selectedOptions,
      isSubmitted: isSubmitted ?? this.isSubmitted,
      isRevealed: isRevealed ?? this.isRevealed,
      draftText: draftText ?? this.draftText,
      ratedMastery: ratedMastery ?? this.ratedMastery,
      blankInputs: blankInputs ?? this.blankInputs,
      blankResults: blankResults ?? this.blankResults,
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
  final ValueChanged<List<String>>? onBlankInputsChanged;
  final VoidCallback? onSubmitFillBlank;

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
    this.onBlankInputsChanged,
    this.onSubmitFillBlank,
  });

  @override
  State<StudyQuestionCard> createState() => _StudyQuestionCardState();
}

class _StudyQuestionCardState extends State<StudyQuestionCard> {
  static const List<String> _circledNumbers = [
    '①',
    '②',
    '③',
    '④',
    '⑤',
    '⑥',
    '⑦',
    '⑧',
    '⑨',
    '⑩',
    '⑪',
    '⑫',
  ];

  late final TextEditingController _draftCtrl;
  final List<TextEditingController> _blankCtrls = [];
  final List<FocusNode> _blankFocusNodes = [];

  @override
  void initState() {
    super.initState();
    _draftCtrl = TextEditingController(text: widget.quizState.draftText);
    _syncBlankControllers(forceResetText: true);
  }

  @override
  void didUpdateWidget(covariant StudyQuestionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final questionChanged = oldWidget.question.id != widget.question.id ||
        oldWidget.question.type != widget.question.type ||
        oldWidget.question.blankSlotCount != widget.question.blankSlotCount;

    if (oldWidget.question.id != widget.question.id ||
        (widget.quizState.draftText != _draftCtrl.text &&
            widget.quizState.draftText.isEmpty &&
            !widget.quizState.isRevealed)) {
      _draftCtrl.text = widget.quizState.draftText;
    }

    final attemptWasReset =
        (oldWidget.quizState.isSubmitted && !widget.quizState.isSubmitted) ||
        (oldWidget.quizState.isRevealed &&
            !widget.quizState.isRevealed &&
            widget.quizState.blankInputs.isEmpty);

    if (questionChanged || attemptWasReset) {
      _syncBlankControllers(forceResetText: true);
    } else if (widget.question.type == QuestionType.fillBlank) {
      _syncBlankControllers(forceResetText: false);
    }
  }

  void _syncBlankControllers({required bool forceResetText}) {
    if (widget.question.type != QuestionType.fillBlank) {
      for (final c in _blankCtrls) {
        c.dispose();
      }
      for (final f in _blankFocusNodes) {
        f.dispose();
      }
      _blankCtrls.clear();
      _blankFocusNodes.clear();
      return;
    }

    final targetCount = widget.question.blankSlotCount;
    while (_blankCtrls.length < targetCount) {
      final idx = _blankCtrls.length;
      final initial = idx < widget.quizState.blankInputs.length
          ? widget.quizState.blankInputs[idx]
          : '';
      _blankCtrls.add(TextEditingController(text: initial));
      _blankFocusNodes.add(FocusNode());
    }
    while (_blankCtrls.length > targetCount) {
      _blankCtrls.removeLast().dispose();
      _blankFocusNodes.removeLast().dispose();
    }

    if (forceResetText) {
      for (var i = 0; i < targetCount; i++) {
        final desired = i < widget.quizState.blankInputs.length
            ? widget.quizState.blankInputs[i]
            : '';
        if (_blankCtrls[i].text != desired) {
          _blankCtrls[i].text = desired;
        }
      }
    }
  }

  List<String> _currentBlankValues() =>
      _blankCtrls.map((c) => c.text).toList(growable: false);

  String _circledIndex(int index) {
    if (index >= 0 && index < _circledNumbers.length) {
      return _circledNumbers[index];
    }
    return '(${index + 1})';
  }

  String _formatBlankStandardDisplay(String raw) {
    return raw
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .join(' / ');
  }

  String _formatBlankInlineStandard(String raw) {
    final parts = raw
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return raw.trim();
    return parts.first;
  }

  @override
  void dispose() {
    _draftCtrl.dispose();
    for (final c in _blankCtrls) {
      c.dispose();
    }
    for (final f in _blankFocusNodes) {
      f.dispose();
    }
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
                // Question Type Pill + Bold Stem (with inline blank slots for fillBlank)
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
                      child: _buildStemWidget(
                        isDark: isDark,
                        primaryGreen: primaryGreen,
                        textPrimary: textPrimary,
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

  Widget _buildStemWidget({
    required bool isDark,
    required Color primaryGreen,
    required Color textPrimary,
  }) {
    final q = widget.question;
    final baseStyle = TextStyle(
      color: textPrimary,
      fontSize: 19.5,
      fontWeight: FontWeight.w700,
      height: 1.5,
    );

    if (q.type != QuestionType.fillBlank ||
        !Question.blankPlaceholderPattern.hasMatch(q.stem)) {
      return Text(q.stem, style: baseStyle);
    }

    final matches = Question.blankPlaceholderPattern.allMatches(q.stem).toList();
    final standards = q.effectiveBlankAnswers;
    final state = widget.quizState;
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      if (m.start > cursor) {
        spans.add(TextSpan(text: q.stem.substring(cursor, m.start)));
      }
      final stdRaw = i < standards.length ? standards[i] : '';
      final userVal = i < _blankCtrls.length
          ? _blankCtrls[i].text.trim()
          : (i < state.blankInputs.length ? state.blankInputs[i].trim() : '');
      final isSlotCorrect = i < state.blankResults.length
          ? state.blankResults[i]
          : false;

      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _buildInlineBlankSlot(
            slotIndex: i,
            standardRaw: stdRaw,
            userValue: userVal,
            isSlotCorrect: isSlotCorrect,
            isDark: isDark,
            primaryGreen: primaryGreen,
          ),
        ),
      );
      cursor = m.end;
    }

    if (cursor < q.stem.length) {
      spans.add(TextSpan(text: q.stem.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }

  Widget _buildInlineBlankSlot({
    required int slotIndex,
    required String standardRaw,
    required String userValue,
    required bool isSlotCorrect,
    required bool isDark,
    required Color primaryGreen,
  }) {
    final state = widget.quizState;
    final numLabel = _circledIndex(slotIndex);
    final stdInline = _formatBlankInlineStandard(standardRaw);

    Color bgColor;
    Color borderColor;
    Color textColor;
    String displayText;
    VoidCallback? onTap;

    if (widget.isMemorizeMode) {
      if (widget.isAnswerMasked) {
        bgColor = isDark
            ? primaryGreen.withValues(alpha: 0.14)
            : AppColors.answerCardMint;
        borderColor = primaryGreen.withValues(alpha: 0.55);
        textColor = primaryGreen;
        displayText = '$numLabel ______';
        onTap = widget.onToggleTempReveal;
      } else {
        bgColor = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
        borderColor = primaryGreen;
        textColor = primaryGreen;
        displayText = stdInline.isNotEmpty
            ? '$numLabel $stdInline'
            : '$numLabel ______';
      }
    } else if (state.isSubmitted) {
      if (isSlotCorrect) {
        bgColor = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
        borderColor = primaryGreen;
        textColor = primaryGreen;
        displayText =
            '$numLabel ✓ ${userValue.isNotEmpty ? userValue : stdInline}';
      } else {
        bgColor = isDark
            ? AppColors.errorCoral.withValues(alpha: 0.2)
            : AppColors.errorSoft;
        borderColor = AppColors.errorCoral;
        textColor = AppColors.errorCoral;
        displayText =
            '$numLabel ✕ ${userValue.isNotEmpty ? userValue : '未作答'}';
      }
    } else if (state.isRevealed) {
      bgColor = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
      borderColor = primaryGreen;
      textColor = primaryGreen;
      displayText = stdInline.isNotEmpty
          ? '$numLabel $stdInline'
          : '$numLabel ______';
    } else {
      final hasUser = userValue.isNotEmpty;
      bgColor = hasUser
          ? (isDark
              ? primaryGreen.withValues(alpha: 0.16)
              : AppColors.answerCardMint.withValues(alpha: 0.75))
          : (isDark ? AppColors.darkSurface : AppColors.lightSurface);
      borderColor = hasUser
          ? primaryGreen
          : (isDark ? AppColors.darkTextSecondary : AppColors.textMuted);
      textColor = hasUser
          ? primaryGreen
          : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary);
      displayText = hasUser ? '$numLabel $userValue' : '$numLabel ______';
      if (slotIndex < _blankFocusNodes.length) {
        onTap = () => _blankFocusNodes[slotIndex].requestFocus();
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: borderColor, width: 1.4),
          ),
          child: Text(
            displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: textColor,
              height: 1.25,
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

    // ② True/False Memorize Mode
    if (q.type == QuestionType.trueFalse) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTrueFalseDualCards(
            isDark: isDark,
            primaryGreen: primaryGreen,
            isQuizMode: false,
            isMasked: masked,
          ),
          const SizedBox(height: 18),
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

    // ① Fill-in-the-blank Memorize Mode
    if (q.type == QuestionType.fillBlank) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (masked)
            _buildMaskedAnswerOverlay(isDark, primaryGreen)
          else ...[
            _buildFillBlankReferenceCard(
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

    // ③ Essay Memorize Mode + Single/Multi Choice + Other Subjective
    final isEssay = q.type == QuestionType.essay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (q.type.isChoice && q.options.isNotEmpty) ...[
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
            title: isEssay ? '参考解答' : '参考答案',
            showRemaskAction: true,
            useStepBlocks: isEssay,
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

    // ② True/False Quiz Mode (Dedicated Dual Large Cards)
    if (q.type == QuestionType.trueFalse) {
      final isCorrect = q.checkObjectiveAnswer(state.selectedOptions);
      final correctVal = q.trueFalseCorrectValue;
      final correctDisplay = correctVal == null
          ? q.correctOptionLabels.join('、')
          : (correctVal ? '正确' : '错误');

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTrueFalseDualCards(
            isDark: isDark,
            primaryGreen: primaryGreen,
            isQuizMode: true,
            isMasked: false,
          ),
          if (state.isSubmitted) ...[
            const SizedBox(height: 16),
            _buildResultBanner(
              isDark: isDark,
              primaryGreen: primaryGreen,
              isPositive: isCorrect,
              message: isCorrect
                  ? '回答正确！正确答案：$correctDisplay'
                  : '回答错误（已记入错题）· 正确答案：$correctDisplay',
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

    // Single / Multiple Choice Quiz Mode
    if (q.type.isChoice) {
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
            _buildResultBanner(
              isDark: isDark,
              primaryGreen: primaryGreen,
              isPositive: isCorrect,
              message: isCorrect
                  ? '回答正确！正确答案：${q.correctOptionLabels.join('、')}'
                  : '回答错误（已记入错题）· 正确答案：${q.correctOptionLabels.join('、')}',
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

    // ① Fill-in-the-blank Quiz Mode (Dedicated Per-Blank Inputs + Auto Grading)
    if (q.type == QuestionType.fillBlank) {
      return _buildFillBlankQuizContent(isDark, primaryGreen);
    }

    // ③ Essay Quiz Mode (Spacious Step-by-Step Draft + 参考解答 + Custom Self-Rate)
    if (q.type == QuestionType.essay) {
      return _buildEssayQuizContent(isDark, primaryGreen);
    }

    // Other Subjective Question (思考题 / 简答题 / 名词解释)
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
          _buildSelfEvaluationBar(
            isDark: isDark,
            primaryGreen: primaryGreen,
            currentRated: state.ratedMastery,
          ),
          const SizedBox(height: 14),
          _buildUserNoteAndQuickChips(isDark, primaryGreen),
        ],
      ],
    );
  }

  Widget _buildFillBlankQuizContent(bool isDark, Color primaryGreen) {
    final q = widget.question;
    final state = widget.quizState;
    final slotCount = q.blankSlotCount;
    final standards = q.effectiveBlankAnswers;

    if (!state.isSubmitted && !state.isRevealed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < slotCount; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppColors.darkDivider : AppColors.divider,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkAnswerCard
                            : AppColors.answerCardMint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '第 ${i + 1} 空',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: primaryGreen,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: ValueKey('fill_blank_input_${q.id}_$i'),
                        controller: _blankCtrls[i],
                        focusNode: _blankFocusNodes[i],
                        textInputAction: i < slotCount - 1
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onChanged: (_) {
                          setState(() {});
                          widget.onBlankInputsChanged?.call(
                            _currentBlankValues(),
                          );
                        },
                        onSubmitted: (_) {
                          if (i < slotCount - 1) {
                            _blankFocusNodes[i + 1].requestFocus();
                          } else {
                            widget.onSubmitFillBlank?.call();
                          }
                        },
                        decoration: InputDecoration(
                          hintText: '输入第 ${i + 1} 空答案…',
                          hintStyle: TextStyle(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textMuted,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: widget.onSubmitFillBlank,
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryGreen,
                    foregroundColor:
                        isDark ? AppColors.darkBackground : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.fact_check_outlined, size: 19),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '提交判分',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed: widget.onRevealSubjectiveAnswer,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryGreen,
                    side: BorderSide(color: primaryGreen.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '直接看答案',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Submitted with auto-grading comparison cards
    if (state.isSubmitted) {
      final results = state.blankResults.length == slotCount
          ? state.blankResults
          : q.evaluateFillBlankAnswers(state.blankInputs);
      final correctCount = results.where((ok) => ok).length;
      final allCorrect = results.isNotEmpty && correctCount == slotCount;
      final isOverriddenMastered =
          !allCorrect && state.ratedMastery == MasteryStatus.mastered;

      final bannerPositive = allCorrect || isOverriddenMastered;
      final bannerMessage = allCorrect
          ? '全部填对！共 $slotCount 空全部正确'
          : (isOverriddenMastered
              ? '已人工改判为已掌握（原匹配 $correctCount / $slotCount 空）'
              : '答对 $correctCount / $slotCount 空（已记入错题）');

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildResultBanner(
            isDark: isDark,
            primaryGreen: primaryGreen,
            isPositive: bannerPositive,
            message: bannerMessage,
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < slotCount; i++)
            _buildBlankComparisonCard(
              index: i,
              userVal: i < state.blankInputs.length
                  ? state.blankInputs[i].trim()
                  : '',
              standardRaw: i < standards.length ? standards[i] : '',
              isCorrect: i < results.length && results[i],
              isDark: isDark,
              primaryGreen: primaryGreen,
            ),
          const SizedBox(height: 6),
          // Lightweight manual override + retry bar
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.darkDivider : AppColors.divider,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '表述等价？可人工改判或重做',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _SelfRateButton(
                      label: '标为已掌握',
                      icon: Icons.check_rounded,
                      color: primaryGreen,
                      isSelected: state.ratedMastery == MasteryStatus.mastered,
                      onTap: () =>
                          widget.onSelfRateMastery(MasteryStatus.mastered),
                    ),
                    _SelfRateButton(
                      label: '记入错题',
                      icon: Icons.close_rounded,
                      color: AppColors.errorCoral,
                      isSelected: state.ratedMastery == MasteryStatus.wrong,
                      onTap: () => widget.onSelfRateMastery(MasteryStatus.wrong),
                    ),
                    OutlinedButton.icon(
                      onPressed: widget.onResetQuizAttempt,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('重做'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildFillBlankReferenceCard(
            isDark: isDark,
            primaryGreen: primaryGreen,
            title: '参考答案与解析',
            showRemaskAction: false,
          ),
          const SizedBox(height: 14),
          _buildUserNoteAndQuickChips(isDark, primaryGreen),
        ],
      );
    }

    // Directly revealed without submitting ("直接看答案")
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFillBlankReferenceCard(
          isDark: isDark,
          primaryGreen: primaryGreen,
          title: '参考答案',
          showRemaskAction: false,
        ),
        const SizedBox(height: 16),
        _buildSelfEvaluationBar(
          isDark: isDark,
          primaryGreen: primaryGreen,
          currentRated: state.ratedMastery,
          showRetryButton: true,
        ),
        const SizedBox(height: 14),
        _buildUserNoteAndQuickChips(isDark, primaryGreen),
      ],
    );
  }

  Widget _buildBlankComparisonCard({
    required int index,
    required String userVal,
    required String standardRaw,
    required bool isCorrect,
    required bool isDark,
    required Color primaryGreen,
  }) {
    final bgColor = isCorrect
        ? (isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint)
        : (isDark
            ? AppColors.errorCoral.withValues(alpha: 0.16)
            : AppColors.errorSoft);
    final accentColor = isCorrect ? primaryGreen : AppColors.errorCoral;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final stdDisplay = _formatBlankStandardDisplay(standardRaw);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.65),
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '第 ${index + 1} 空',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isCorrect ? '✓ 正确' : '✕ 未匹配',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '你的作答：${userVal.isEmpty ? '（未填写）' : userVal}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isCorrect ? textPrimary : AppColors.errorCoral,
              ),
            ),
            if (stdDisplay.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '标准答案：$stdDisplay',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: primaryGreen,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEssayQuizContent(bool isDark, Color primaryGreen) {
    final state = widget.quizState;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;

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
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.draw_outlined,
                    size: 16,
                    color: primaryGreen,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '解题步骤与推导草稿区',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _draftCtrl,
                minLines: 4,
                maxLines: 10,
                onChanged: widget.onDraftTextChanged,
                decoration: InputDecoration(
                  hintText: '分步写下你的解题过程、公式推导或核心论点（可选）…',
                  hintStyle: TextStyle(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textMuted,
                  ),
                  border: InputBorder.none,
                ),
              ),
            ],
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
            icon: const Icon(Icons.menu_book_rounded, size: 20),
            label: const Text(
              '查看参考解答',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          )
        else ...[
          _buildReferenceAnswerCard(
            isDark: isDark,
            primaryGreen: primaryGreen,
            title: '参考解答',
            showRemaskAction: false,
            useStepBlocks: true,
          ),
          const SizedBox(height: 16),
          _buildSelfEvaluationBar(
            isDark: isDark,
            primaryGreen: primaryGreen,
            currentRated: state.ratedMastery,
            wrongLabel: '未掌握（记入错题）',
            learningLabel: '部分正确（模糊）',
            masteredLabel: '完全掌握',
          ),
          const SizedBox(height: 14),
          _buildUserNoteAndQuickChips(isDark, primaryGreen),
        ],
      ],
    );
  }

  Widget _buildTrueFalseDualCards({
    required bool isDark,
    required Color primaryGreen,
    required bool isQuizMode,
    required bool isMasked,
  }) {
    final q = widget.question;
    final opts = q.effectiveOptions;
    final state = widget.quizState;
    final correctVal = q.trueFalseCorrectValue;

    QuestionOption trueOpt = const QuestionOption(label: 'A', text: '正确');
    QuestionOption falseOpt = const QuestionOption(label: 'B', text: '错误');
    if (opts.length >= 2) {
      final foundTrue = opts.where((o) => o.text.contains('正确')).toList();
      final foundFalse = opts.where((o) => o.text.contains('错误')).toList();
      trueOpt = foundTrue.isNotEmpty ? foundTrue.first : opts[0];
      falseOpt = foundFalse.isNotEmpty ? foundFalse.first : opts[1];
    }

    final selectedSet =
        state.selectedOptions.map((e) => e.toUpperCase()).toSet();

    bool isCardCorrect(bool isTrueCard) {
      if (correctVal != null) return correctVal == isTrueCard;
      final label = (isTrueCard ? trueOpt.label : falseOpt.label).toUpperCase();
      return q.correctOptionLabels.map((e) => e.toUpperCase()).contains(label);
    }

    Widget buildBigCard({
      required bool isTrueCard,
      required QuestionOption option,
    }) {
      final isSelected = selectedSet.contains(option.label.toUpperCase());
      final cardIsCorrect = isCardCorrect(isTrueCard);

      final bool highlightCorrect = isQuizMode
          ? (state.isSubmitted && cardIsCorrect)
          : (!isMasked && cardIsCorrect);
      final bool highlightWrong =
          isQuizMode && state.isSubmitted && isSelected && !cardIsCorrect;

      Color bgColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
      Color borderColor = isDark ? AppColors.darkDivider : AppColors.divider;
      Color iconBg = isTrueCard
          ? primaryGreen.withValues(alpha: isDark ? 0.16 : 0.1)
          : AppColors.errorCoral.withValues(alpha: isDark ? 0.16 : 0.1);
      Color iconFg = isTrueCard ? primaryGreen : AppColors.errorCoral;
      Color labelColor =
          isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;

      if (highlightCorrect) {
        bgColor = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
        borderColor = primaryGreen;
        iconBg = primaryGreen;
        iconFg = isDark ? AppColors.darkBackground : Colors.white;
        labelColor = primaryGreen;
      } else if (highlightWrong) {
        bgColor = isDark
            ? AppColors.errorCoral.withValues(alpha: 0.18)
            : AppColors.errorSoft;
        borderColor = AppColors.errorCoral;
        iconBg = AppColors.errorCoral;
        iconFg = Colors.white;
        labelColor = AppColors.errorCoral;
      }

      VoidCallback? onTap;
      if (isQuizMode) {
        onTap = state.isSubmitted
            ? null
            : () => widget.onTapObjectiveOption(option.label);
      } else if (isMasked) {
        onTap = widget.onToggleTempReveal;
      }

      return Expanded(
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            key: ValueKey('tf_card_${isTrueCard ? 'true' : 'false'}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: borderColor,
                  width: (highlightCorrect || highlightWrong) ? 2.0 : 1.2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isTrueCard ? Icons.check_rounded : Icons.close_rounded,
                      size: 26,
                      color: iconFg,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isTrueCard ? '✓ 正确' : '✕ 错误',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (highlightCorrect || highlightWrong) ...[
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: highlightCorrect
                              ? primaryGreen.withValues(alpha: 0.14)
                              : AppColors.errorCoral.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              highlightCorrect
                                  ? Icons.check_circle_rounded
                                  : Icons.cancel_rounded,
                              size: 14,
                              color: highlightCorrect
                                  ? primaryGreen
                                  : AppColors.errorCoral,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              highlightCorrect ? '正确答案' : '你的选择',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: highlightCorrect
                                    ? primaryGreen
                                    : AppColors.errorCoral,
                              ),
                            ),
                          ],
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
    }

    return Row(
      children: [
        buildBigCard(isTrueCard: true, option: trueOpt),
        const SizedBox(width: 14),
        buildBigCard(isTrueCard: false, option: falseOpt),
      ],
    );
  }

  Widget _buildResultBanner({
    required bool isDark,
    required Color primaryGreen,
    required bool isPositive,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isPositive
            ? (isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint)
            : (isDark
                ? AppColors.errorCoral.withValues(alpha: 0.18)
                : AppColors.errorSoft),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isPositive ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: isPositive ? primaryGreen : AppColors.errorCoral,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isPositive ? primaryGreen : AppColors.errorCoral,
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

  Widget _buildFillBlankReferenceCard({
    required bool isDark,
    required Color primaryGreen,
    required String title,
    required bool showRemaskAction,
  }) {
    final q = widget.question;
    final standards = q.effectiveBlankAnswers;
    final cardBg = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
    final headingColor =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final bodyColor = isDark
        ? AppColors.darkTextPrimary.withValues(alpha: 0.92)
        : const Color(0xFF282E34);
    final badgeBg = isDark ? AppColors.darkBadgeGreen : primaryGreen;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: isDark ? Border.all(color: AppColors.darkAnswerBorder) : null,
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
          const SizedBox(height: 16),
          if (standards.isNotEmpty)
            for (var i = 0; i < standards.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '第 ${i + 1} 空',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatBlankStandardDisplay(standards[i]),
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: headingColor,
                            height: 1.4,
                          ),
                        ),
                        if (i < q.answerPoints.length &&
                            q.answerPoints[i].detail.trim().isNotEmpty &&
                            q.answerPoints[i].detail.trim() !=
                                _formatBlankStandardDisplay(standards[i])) ...[
                          const SizedBox(height: 3),
                          Text(
                            q.answerPoints[i].detail.trim(),
                            style: TextStyle(
                              fontSize: 14.5,
                              color: bodyColor,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (i < standards.length - 1) const SizedBox(height: 12),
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

  Widget _buildReferenceAnswerCard({
    required bool isDark,
    required Color primaryGreen,
    required String title,
    required bool showRemaskAction,
    bool useStepBlocks = false,
  }) {
    final q = widget.question;
    final points = q.effectiveAnswerPoints;
    final cardBg = isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
    final headingColor =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final bodyColor = isDark
        ? AppColors.darkTextPrimary.withValues(alpha: 0.92)
        : const Color(0xFF282E34);
    final stepBg = isDark
        ? AppColors.darkBackground.withValues(alpha: 0.45)
        : Colors.white.withValues(alpha: 0.65);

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
          if (points.isNotEmpty && useStepBlocks)
            for (var i = 0; i < points.length; i++) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: stepBg,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkAnswerBorder
                        : AppColors.answerCardBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: primaryGreen,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.darkBackground
                                  : Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            points[i].title,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: headingColor,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      points[i].detail,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w400,
                        color: bodyColor,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < points.length - 1) const SizedBox(height: 12),
            ]
          else if (points.isNotEmpty)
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

  Widget _buildSelfEvaluationBar({
    required bool isDark,
    required Color primaryGreen,
    required MasteryStatus? currentRated,
    String wrongLabel = '没记住（记入错题）',
    String learningLabel = '有点模糊',
    String masteredLabel = '已掌握',
    bool showRetryButton = false,
  }) {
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
              if (showRetryButton)
                TextButton(
                  onPressed: widget.onResetQuizAttempt,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('重做'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _SelfRateButton(
                label: wrongLabel,
                icon: Icons.close_rounded,
                color: AppColors.errorCoral,
                isSelected: currentRated == MasteryStatus.wrong,
                onTap: () => widget.onSelfRateMastery(MasteryStatus.wrong),
              ),
              _SelfRateButton(
                label: learningLabel,
                icon: Icons.help_outline_rounded,
                color: AppColors.warningAmber,
                isSelected: currentRated == MasteryStatus.learning,
                onTap: () => widget.onSelfRateMastery(MasteryStatus.learning),
              ),
              _SelfRateButton(
                label: masteredLabel,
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
