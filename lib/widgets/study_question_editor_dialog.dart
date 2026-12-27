import 'package:flutter/material.dart';

import '../models/question.dart';
import '../theme/app_theme.dart';

Future<Question?> showStudyQuestionEditorDialog({
  required BuildContext context,
  required String deckId,
  Question? existingQuestion,
  List<String> suggestedChapters = const [],
}) {
  return showModalBottomSheet<Question>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StudyQuestionEditorSheet(
      deckId: deckId,
      existingQuestion: existingQuestion,
      suggestedChapters: suggestedChapters,
    ),
  );
}

class StudyQuestionEditorSheet extends StatefulWidget {
  final String deckId;
  final Question? existingQuestion;
  final List<String> suggestedChapters;

  const StudyQuestionEditorSheet({
    super.key,
    required this.deckId,
    this.existingQuestion,
    this.suggestedChapters = const [],
  });

  @override
  State<StudyQuestionEditorSheet> createState() =>
      _StudyQuestionEditorSheetState();
}

class _StudyQuestionEditorSheetState extends State<StudyQuestionEditorSheet> {
  late QuestionType _type;
  late TextEditingController _chapterCtrl;
  late TextEditingController _stemCtrl;
  late TextEditingController _answerCtrl;
  late TextEditingController _explanationCtrl;
  late List<TextEditingController> _optionCtrls;
  late List<TextEditingController> _blankAnswerCtrls;
  late Set<String> _correctLabels;

  static const List<String> _alphabet = ['A', 'B', 'C', 'D', 'E', 'F'];
  static const int _maxBlanks = 12;

  @override
  void initState() {
    super.initState();
    final q = widget.existingQuestion;
    _type = q?.type ?? QuestionType.thinking;
    _chapterCtrl = TextEditingController(
      text: q?.chapter ??
          (widget.suggestedChapters.isNotEmpty
              ? widget.suggestedChapters.first
              : '第 1 章  默认章节'),
    );
    _stemCtrl = TextEditingController(text: q?.stem ?? '');
    final initialAnswer =
        (q != null && q.answerPoints.isNotEmpty && q.answerText.trim().isEmpty)
            ? q.answerPoints.map((p) => '${p.title}\n${p.detail}').join('\n\n')
            : (q?.answerText ?? '');
    _answerCtrl = TextEditingController(text: initialAnswer);
    _explanationCtrl = TextEditingController(text: q?.explanation ?? '');

    if (q != null && q.options.isNotEmpty) {
      _optionCtrls =
          q.options.map((o) => TextEditingController(text: o.text)).toList();
    } else if (_type == QuestionType.trueFalse) {
      _optionCtrls = [
        TextEditingController(text: '正确'),
        TextEditingController(text: '错误'),
      ];
    } else {
      _optionCtrls = [
        TextEditingController(text: ''),
        TextEditingController(text: ''),
        TextEditingController(text: ''),
        TextEditingController(text: ''),
      ];
    }

    if (q != null && q.type == QuestionType.fillBlank) {
      final existingBlanks = q.effectiveBlankAnswers;
      if (existingBlanks.isNotEmpty) {
        _blankAnswerCtrls = existingBlanks
            .map((a) => TextEditingController(text: a))
            .toList();
      } else {
        _blankAnswerCtrls = [TextEditingController()];
      }
    } else {
      _blankAnswerCtrls = [TextEditingController()];
    }

    if (_type == QuestionType.trueFalse && q != null) {
      final tfVal = q.trueFalseCorrectValue ?? true;
      _correctLabels = {tfVal ? 'A' : 'B'};
    } else {
      _correctLabels = {
        ...(q?.correctOptionLabels.map((e) => e.toUpperCase()) ?? const ['A']),
      };
    }
  }

  @override
  void dispose() {
    _chapterCtrl.dispose();
    _stemCtrl.dispose();
    _answerCtrl.dispose();
    _explanationCtrl.dispose();
    for (final c in _optionCtrls) {
      c.dispose();
    }
    for (final c in _blankAnswerCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _onTypeChanged(QuestionType newType) {
    setState(() {
      _type = newType;
      if (newType == QuestionType.trueFalse) {
        for (final c in _optionCtrls) {
          c.dispose();
        }
        _optionCtrls = [
          TextEditingController(text: '正确'),
          TextEditingController(text: '错误'),
        ];
        if (!_correctLabels.contains('A') && !_correctLabels.contains('B')) {
          _correctLabels = {'A'};
        } else {
          _correctLabels = {_correctLabels.first};
        }
      } else if (newType == QuestionType.singleChoice) {
        if (_optionCtrls.length < 2) {
          _optionCtrls.add(TextEditingController());
        }
        if (_correctLabels.length > 1) {
          _correctLabels = {_correctLabels.first};
        } else if (_correctLabels.isEmpty) {
          _correctLabels = {'A'};
        }
      } else if (newType == QuestionType.fillBlank) {
        if (_blankAnswerCtrls.isEmpty) {
          _blankAnswerCtrls.add(TextEditingController());
        }
      }
    });
  }

  void _insertBlankPlaceholder() {
    const token = '________';
    final text = _stemCtrl.text;
    final sel = _stemCtrl.selection;
    String nextText;
    int nextOffset;

    if (sel.isValid && sel.start >= 0 && sel.end <= text.length) {
      nextText = text.replaceRange(sel.start, sel.end, token);
      nextOffset = sel.start + token.length;
    } else {
      nextText = '$text$token';
      nextOffset = nextText.length;
    }

    _stemCtrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );

    final placeholderCount =
        Question.blankPlaceholderPattern.allMatches(nextText).length;
    if (placeholderCount > _blankAnswerCtrls.length &&
        _blankAnswerCtrls.length < _maxBlanks) {
      setState(() {
        while (_blankAnswerCtrls.length < placeholderCount &&
            _blankAnswerCtrls.length < _maxBlanks) {
          _blankAnswerCtrls.add(TextEditingController());
        }
      });
    }
  }

  void _save() {
    final stem = _stemCtrl.text.trim();
    if (stem.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写题干内容')),
      );
      return;
    }

    final chapter = _chapterCtrl.text.trim().isEmpty
        ? '默认章节'
        : _chapterCtrl.text.trim();

    List<QuestionOption> builtOptions = const [];
    List<String> builtCorrect = const [];
    List<String> builtBlankAnswers = const [];

    if (_type == QuestionType.trueFalse) {
      builtOptions = const [
        QuestionOption(label: 'A', text: '正确'),
        QuestionOption(label: 'B', text: '错误'),
      ];
      final isTrue = !_correctLabels.contains('B');
      builtCorrect = [isTrue ? 'A' : 'B'];
    } else if (_type.isChoice) {
      final opts = <QuestionOption>[];
      for (var i = 0; i < _optionCtrls.length && i < _alphabet.length; i++) {
        final txt = _optionCtrls[i].text.trim();
        if (txt.isNotEmpty || i < 2) {
          opts.add(
            QuestionOption(
              label: _alphabet[i],
              text: txt.isEmpty ? '选项 ${_alphabet[i]}' : txt,
            ),
          );
        }
      }
      builtOptions = opts;
      final validLabels = opts.map((o) => o.label).toSet();
      builtCorrect =
          _correctLabels.where((l) => validLabels.contains(l)).toList()..sort();
      if (builtCorrect.isEmpty && opts.isNotEmpty) {
        builtCorrect = [opts.first.label];
      }
    }

    var rawAnswer = _answerCtrl.text.trim();
    List<AnswerPoint> parsedPoints;

    if (_type == QuestionType.fillBlank) {
      builtBlankAnswers = _blankAnswerCtrls
          .map((c) => c.text.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (builtBlankAnswers.isNotEmpty) {
        rawAnswer = [
          for (var i = 0; i < builtBlankAnswers.length; i++)
            '第 ${i + 1} 空：${builtBlankAnswers[i]}',
        ].join('\n');
        parsedPoints = [
          for (var i = 0; i < builtBlankAnswers.length; i++)
            AnswerPoint(
              title: '第 ${i + 1} 空',
              detail: builtBlankAnswers[i]
                  .split('|')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .join(' / '),
            ),
        ];
      } else {
        parsedPoints = const [];
      }
    } else {
      if (rawAnswer.isEmpty && _type == QuestionType.trueFalse) {
        final isTrue = builtCorrect.isNotEmpty && builtCorrect.first == 'A';
        rawAnswer = isTrue ? '正确答案：A（正确）' : '正确答案：B（错误）';
      } else if (rawAnswer.isEmpty &&
          _type.isChoice &&
          builtCorrect.isNotEmpty) {
        rawAnswer = '正确答案：${builtCorrect.join('、')}';
      }
      parsedPoints = Question.parsePointsFromText(rawAnswer);
    }

    final base = widget.existingQuestion;
    final result = Question(
      id: base?.id ?? '${widget.deckId}_q_${DateTime.now().microsecondsSinceEpoch}',
      deckId: base?.deckId ?? widget.deckId,
      chapter: chapter,
      orderIndex: base?.orderIndex ?? 0,
      type: _type,
      stem: stem,
      options: builtOptions,
      correctOptionLabels: builtCorrect,
      blankAnswers: builtBlankAnswers,
      answerText: rawAnswer,
      answerPoints: parsedPoints,
      explanation: _explanationCtrl.text.trim(),
      userNote: base?.userNote ?? '',
      sourceUrl: base?.sourceUrl ?? '',
      isFavorite: base?.isFavorite ?? false,
      mastery: base?.mastery ?? MasteryStatus.unseen,
      wrongCount: base?.wrongCount ?? 0,
      reviewCount: base?.reviewCount ?? 0,
      lastUserOptions: base?.lastUserOptions ?? const [],
      lastUserText: base?.lastUserText ?? '',
    );

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkSurface : AppColors.lightBackground;
    final primaryGreen =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: bgColor,
            child: Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      Expanded(
                        child: Text(
                          widget.existingQuestion == null ? '新建题目' : '编辑题目',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryGreen,
                        ),
                        child: const Text('保存'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      const Text(
                        '题型',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in QuestionType.values)
                            ChoiceChip(
                              label: Text(t.label),
                              selected: _type == t,
                              onSelected: (_) => _onTypeChanged(t),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _chapterCtrl,
                        decoration: const InputDecoration(
                          labelText: '章节名称',
                          hintText: '例如：第 1 章  绪论',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (widget.suggestedChapters.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in widget.suggestedChapters.take(6))
                              ActionChip(
                                label: Text(
                                  c,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _chapterCtrl.text = c,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (_type == QuestionType.fillBlank) ...[
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '题干与挖空位置',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _insertBlankPlaceholder,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: primaryGreen,
                                visualDensity: VisualDensity.compact,
                                side: BorderSide(
                                  color: primaryGreen.withValues(alpha: 0.6),
                                ),
                              ),
                              icon: const Icon(
                                Icons.space_bar_rounded,
                                size: 17,
                              ),
                              label: const Text('+ 插入空格 (____)'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      TextField(
                        controller: _stemCtrl,
                        minLines: 2,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: '题干内容 *',
                          hintText: _type == QuestionType.fillBlank
                              ? '输入题干，点击上方按钮或输入 ________ 标记空格...'
                              : '输入题目问题或名词...',
                          border: const OutlineInputBorder(),
                        ),
                      ),

                      // True/False dedicated big toggle cards
                      if (_type == QuestionType.trueFalse) ...[
                        const SizedBox(height: 18),
                        const Text(
                          '标准答案',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildTrueFalseSelector(isDark, primaryGreen),
                      ],

                      // Single / Multiple Choice options editor
                      if (_type.isChoice) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _type == QuestionType.multipleChoice
                                    ? '选项设置（点击字母勾选多个正确答案）'
                                    : '选项设置（点击字母设为正确答案）',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_optionCtrls.length < _alphabet.length)
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _optionCtrls.add(TextEditingController());
                                  });
                                },
                                icon: const Icon(Icons.add, size: 16),
                                label: const Text('加选项'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (var i = 0; i < _optionCtrls.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                InkWell(
                                  onTap: () {
                                    final label = _alphabet[i];
                                    setState(() {
                                      if (_type ==
                                          QuestionType.multipleChoice) {
                                        if (_correctLabels.contains(label)) {
                                          if (_correctLabels.length > 1) {
                                            _correctLabels.remove(label);
                                          }
                                        } else {
                                          _correctLabels.add(label);
                                        }
                                      } else {
                                        _correctLabels = {label};
                                      }
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _correctLabels
                                              .contains(_alphabet[i])
                                          ? primaryGreen
                                          : Colors.transparent,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: primaryGreen),
                                    ),
                                    child: Text(
                                      _alphabet[i],
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: _correctLabels
                                                .contains(_alphabet[i])
                                            ? Colors.white
                                            : primaryGreen,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _optionCtrls[i],
                                    decoration: InputDecoration(
                                      hintText: '选项 ${_alphabet[i]} 内容',
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_optionCtrls.length > 2)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        final c = _optionCtrls.removeAt(i);
                                        c.dispose();
                                      });
                                    },
                                  ),
                              ],
                            ),
                          ),
                      ],

                      // Fill-in-the-blank dynamic per-blank answers editor
                      if (_type == QuestionType.fillBlank) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '逐空标准答案',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_blankAnswerCtrls.length < _maxBlanks)
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _blankAnswerCtrls.add(
                                      TextEditingController(),
                                    );
                                  });
                                },
                                icon: const Icon(
                                  Icons.playlist_add_rounded,
                                  size: 18,
                                ),
                                label: const Text('+ 添加一空'),
                              ),
                          ],
                        ),
                        Text(
                          '提示：可用 | 分隔多个等价答案，例如 引导词|Guide Words',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < _blankAnswerCtrls.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 6,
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
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: primaryGreen,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    key: ValueKey('editor_blank_answer_$i'),
                                    controller: _blankAnswerCtrls[i],
                                    decoration: InputDecoration(
                                      labelText: '第 ${i + 1} 空答案',
                                      hintText: '如：引导词|Guide Words',
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_blankAnswerCtrls.length > 1)
                                  IconButton(
                                    tooltip: '删除该空',
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        final c = _blankAnswerCtrls.removeAt(i);
                                        c.dispose();
                                      });
                                    },
                                  ),
                              ],
                            ),
                          ),
                      ] else ...[
                        const SizedBox(height: 18),
                        TextField(
                          controller: _answerCtrl,
                          minLines: _type == QuestionType.essay ? 5 : 4,
                          maxLines: 10,
                          decoration: InputDecoration(
                            labelText: _type == QuestionType.essay
                                ? '参考解答（建议按「步骤 1：...」分段排版）'
                                : '参考答案（支持分点标题自动排版）',
                            hintText: _type == QuestionType.essay
                                ? '示例：\n步骤 1：计算最高合成温度 MTSR\nMTSR = Tp + X × ΔTad = 115℃。\n\n步骤 2：提出防控措施\n改为受控半间歇滴加降低热累积度。'
                                : '示例：\n诱因多\n多品种、间歇生产和频繁切换容易引起误投料。\n\n发展快\n反应失控可导致温压骤升。',
                            alignLabelWithHint: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      TextField(
                        controller: _explanationCtrl,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: '解析 / 记忆口诀（可选）',
                          hintText: '补充助记提示或易错点说明...',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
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
  }

  Widget _buildTrueFalseSelector(bool isDark, Color primaryGreen) {
    final isTrueSelected = !_correctLabels.contains('B');

    Widget buildToggleCard({
      required bool value,
      required bool isSelected,
    }) {
      final accent = value ? primaryGreen : AppColors.errorCoral;
      final bgColor = isSelected
          ? (value
              ? (isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint)
              : (isDark
                  ? AppColors.errorCoral.withValues(alpha: 0.18)
                  : AppColors.errorSoft))
          : (isDark ? AppColors.darkBackground : AppColors.lightSurface);
      final borderColor = isSelected
          ? accent
          : (isDark ? AppColors.darkDivider : AppColors.divider);

      return Expanded(
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: ValueKey('editor_tf_${value ? 'true' : 'false'}'),
            onTap: () {
              setState(() {
                _correctLabels = {value ? 'A' : 'B'};
              });
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: isSelected ? 1.8 : 1.0,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 19,
                      color: isSelected
                          ? accent
                          : (isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textSecondary),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      value ? '✓ 正确' : '✕ 错误',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? accent
                            : (isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        buildToggleCard(value: true, isSelected: isTrueSelected),
        const SizedBox(width: 12),
        buildToggleCard(value: false, isSelected: !isTrueSelected),
      ],
    );
  }
}
