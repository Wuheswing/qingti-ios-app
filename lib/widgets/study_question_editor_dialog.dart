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
  late Set<String> _correctLabels;

  static const List<String> _alphabet = ['A', 'B', 'C', 'D', 'E', 'F'];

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
    final initialAnswer = (q != null && q.answerPoints.isNotEmpty && q.answerText.trim().isEmpty)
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
    _correctLabels = {
      ...(q?.correctOptionLabels.map((e) => e.toUpperCase()) ?? const ['A']),
    };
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
      }
    });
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

    if (_type.isObjective) {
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
    if (rawAnswer.isEmpty && _type.isObjective && builtCorrect.isNotEmpty) {
      rawAnswer = '正确答案：${builtCorrect.join('、')}';
    }
    final parsedPoints = Question.parsePointsFromText(rawAnswer);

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
                      TextField(
                        controller: _stemCtrl,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: '题干内容 *',
                          hintText: '输入题目问题或名词...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_type.isObjective) ...[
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
                            if (_type != QuestionType.trueFalse &&
                                _optionCtrls.length < _alphabet.length)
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
                                    readOnly: _type == QuestionType.trueFalse,
                                    decoration: InputDecoration(
                                      hintText: '选项 ${_alphabet[i]} 内容',
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_type != QuestionType.trueFalse &&
                                    _optionCtrls.length > 2)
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
                      const SizedBox(height: 18),
                      TextField(
                        controller: _answerCtrl,
                        minLines: 4,
                        maxLines: 10,
                        decoration: const InputDecoration(
                          labelText: '参考答案（支持分点标题自动排版）',
                          hintText:
                              '示例：\n诱因多\n多品种、间歇生产和频繁切换容易引起误投料。\n\n发展快\n反应失控可导致温压骤升。',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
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
}
