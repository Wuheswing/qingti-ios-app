import 'dart:convert';

enum QuestionType {
  singleChoice('单选题'),
  multipleChoice('多选题'),
  trueFalse('判断题'),
  fillBlank('填空题'),
  essay('解答题'),
  shortAnswer('简答题'),
  thinking('思考题'),
  termDefinition('名词解释');

  final String label;
  const QuestionType(this.label);

  bool get isChoice =>
      this == QuestionType.singleChoice || this == QuestionType.multipleChoice;

  bool get isObjective =>
      this == QuestionType.singleChoice ||
      this == QuestionType.multipleChoice ||
      this == QuestionType.trueFalse;

  bool get isFillBlank => this == QuestionType.fillBlank;

  bool get isEssayLike =>
      this == QuestionType.essay ||
      this == QuestionType.shortAnswer ||
      this == QuestionType.thinking ||
      this == QuestionType.termDefinition;

  static QuestionType fromString(String raw) {
    final s = raw.trim().toLowerCase();
    for (final t in QuestionType.values) {
      if (t.name.toLowerCase() == s || t.label == raw.trim()) {
        return t;
      }
    }
    if (s.contains('单选') || s == 'single' || s == 'singlechoice') {
      return QuestionType.singleChoice;
    }
    if (s.contains('多选') ||
        s.contains('不定项') ||
        s == 'multi' ||
        s == 'multiple' ||
        s == 'multiplechoice') {
      return QuestionType.multipleChoice;
    }
    if (s.contains('判断') ||
        s.contains('是非') ||
        s == 'tf' ||
        s == 'bool' ||
        s == 'boolean' ||
        s == 'judge' ||
        s == 'truefalse') {
      return QuestionType.trueFalse;
    }
    if (s.contains('填空') ||
        s == 'fill' ||
        s == 'blank' ||
        s == 'cloze' ||
        s == 'fillblank') {
      return QuestionType.fillBlank;
    }
    if (s.contains('解答') ||
        s.contains('计算') ||
        s.contains('案例') ||
        s.contains('综合') ||
        s.contains('分析题') ||
        s.contains('论述') ||
        s == 'essay' ||
        s == 'solution' ||
        s == 'calculation' ||
        s == 'longanswer') {
      return QuestionType.essay;
    }
    if (s.contains('名词') || s == 'term' || s == 'termdefinition') {
      return QuestionType.termDefinition;
    }
    if (s.contains('思考') || s == 'thinking') return QuestionType.thinking;
    if (s.contains('简答') || s.contains('问答') || s == 'shortanswer') {
      return QuestionType.shortAnswer;
    }
    return QuestionType.thinking;
  }
}

enum MasteryStatus {
  unseen('未学'),
  learning('模糊'),
  wrong('错题'),
  mastered('已掌握');

  final String label;
  const MasteryStatus(this.label);

  static MasteryStatus fromString(String raw) {
    for (final m in MasteryStatus.values) {
      if (m.name == raw || m.label == raw) return m;
    }
    return MasteryStatus.unseen;
  }
}

class AnswerPoint {
  final String title;
  final String detail;

  const AnswerPoint({
    required this.title,
    required this.detail,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'detail': detail,
      };

  factory AnswerPoint.fromJson(Map<String, dynamic> json) => AnswerPoint(
        title: (json['title'] ?? '').toString().trim(),
        detail: (json['detail'] ?? '').toString().trim(),
      );
}

class QuestionOption {
  final String label;
  final String text;

  const QuestionOption({
    required this.label,
    required this.text,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'text': text,
      };

  factory QuestionOption.fromJson(Map<String, dynamic> json) => QuestionOption(
        label: (json['label'] ?? '').toString().trim(),
        text: (json['text'] ?? '').toString().trim(),
      );
}

class Question {
  static final RegExp blankPlaceholderPattern = RegExp(
    r'_{2,}|＿{2,}|（\s{1,}）|\(\s{1,}\)|【\s{1,}】|\[\s{1,}\]',
  );

  final String id;
  final String deckId;
  final String chapter;
  final int orderIndex;
  final QuestionType type;
  final String stem;
  final List<QuestionOption> options;
  final List<String> correctOptionLabels;
  final List<String> blankAnswers;
  final String answerText;
  final List<AnswerPoint> answerPoints;
  final String explanation;
  final String userNote;
  final String sourceUrl;
  final bool isFavorite;
  final MasteryStatus mastery;
  final int wrongCount;
  final int reviewCount;
  final List<String> lastUserOptions;
  final String lastUserText;

  const Question({
    required this.id,
    required this.deckId,
    this.chapter = '默认章节',
    this.orderIndex = 0,
    this.type = QuestionType.thinking,
    required this.stem,
    this.options = const [],
    this.correctOptionLabels = const [],
    this.blankAnswers = const [],
    this.answerText = '',
    this.answerPoints = const [],
    this.explanation = '',
    this.userNote = '',
    this.sourceUrl = '',
    this.isFavorite = false,
    this.mastery = MasteryStatus.unseen,
    this.wrongCount = 0,
    this.reviewCount = 0,
    this.lastUserOptions = const [],
    this.lastUserText = '',
  });

  /// Returns structured [AnswerPoint]s if explicitly provided, or derives
  /// clean key-point blocks from [answerText] when formatted with headings/colons.
  List<AnswerPoint> get effectiveAnswerPoints {
    if (answerPoints.isNotEmpty) return answerPoints;
    return parsePointsFromText(answerText);
  }

  /// Resolves per-blank standard answers for [QuestionType.fillBlank].
  /// Each entry may contain synonym alternatives separated by `|` or `/`
  /// (e.g. `引导词|Guide Words`).
  List<String> get effectiveBlankAnswers {
    if (blankAnswers.isNotEmpty) {
      return blankAnswers
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    if (type != QuestionType.fillBlank) return const [];
    return parseBlankAnswersFromText(answerText, answerPoints: answerPoints);
  }

  /// Number of interactive blank input slots for [QuestionType.fillBlank].
  int get blankSlotCount {
    final placeholderCount = blankPlaceholderPattern.allMatches(stem).length;
    final answerCount = effectiveBlankAnswers.length;
    final raw = placeholderCount > answerCount ? placeholderCount : answerCount;
    return raw.clamp(1, 12);
  }

  static List<String> parseBlankAnswersFromText(
    String rawText, {
    List<AnswerPoint> answerPoints = const [],
  }) {
    var source = rawText.trim();
    if (source.isEmpty && answerPoints.isNotEmpty) {
      final first = answerPoints.first;
      if (first.title.contains('填空') || first.title.contains('答案')) {
        source = first.detail.trim();
      } else {
        return answerPoints
            .map((p) => p.detail.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
      }
    }
    if (source.isEmpty) return const [];

    source = source
        .replaceFirst(RegExp(r'^(?:参考答案|标准答案|正确答案|标准填空答案|答案)\s*[：:]\s*'), '')
        .trim();

    // Check explicit numbered / multi-line blanks: `第1空：...` / `1. ...` / `① ...`
    final lines = source
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length >= 2) {
      final extracted = <String>[];
      for (final line in lines) {
        final cleaned = line
            .replaceFirst(
              RegExp(
                r'^(?:第\s*\d+\s*空|空\s*\d+|\d+[\.\、\)]|\(\d+\)|（\d+）|[①②③④⑤⑥⑦⑧⑨⑩]|[\-\*•])\s*[：:]?\s*',
              ),
              '',
            )
            .trim();
        if (cleaned.isNotEmpty) extracted.add(cleaned);
      }
      if (extracted.isNotEmpty) return extracted;
    }

    // Semicolon-separated multi-blank line: `引导词；工艺参数`
    if (source.contains('；') || source.contains(';')) {
      final parts = source
          .split(RegExp(r'[；;]'))
          .map(
            (p) => p
                .replaceFirst(
                  RegExp(
                    r'^(?:第\s*\d+\s*空|空\s*\d+|\d+[\.\、\)]|\(\d+\)|（\d+）|[①②③④⑤⑥⑦⑧⑨⑩])\s*[：:]?\s*',
                  ),
                  '',
                )
                .trim(),
          )
          .where((p) => p.isNotEmpty)
          .toList();
      if (parts.length >= 2) return parts;
    }

    // Single blank answer
    final single = source
        .replaceFirst(RegExp(r'^(?:第\s*1\s*空|空\s*1)\s*[：:]\s*'), '')
        .trim();
    return single.isEmpty ? const [] : [single];
  }

  static String _normalizeBlankToken(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.trim().toLowerCase().runes) {
      // Full-width ASCII (FF01..FF5E) -> half-width (0021..007E)
      if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buf.writeCharCode(rune - 0xFEE0);
      } else if (rune == 0x3000) {
        buf.write(' ');
      } else {
        buf.writeCharCode(rune);
      }
    }
    return buf
        .toString()
        .replaceAll(RegExp(r'[\s，,。\.、；;：:“”"‘’`]+'), '')
        .trim();
  }

  /// Expands a single blank standard answer into accepted variants,
  /// e.g. `引导词（Guide Words）` accepts `引导词`, `Guide Words`, and full form;
  /// `导热系数|热导率` accepts either synonym.
  static Set<String> _expandBlankVariants(String standardRaw) {
    final variants = <String>{};

    void addCandidate(String s) {
      final norm = _normalizeBlankToken(s);
      if (norm.isNotEmpty) variants.add(norm);
    }

    addCandidate(standardRaw);
    for (final part in standardRaw.split(RegExp(r'[|/｜]|(?:\s+或\s+)'))) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      addCandidate(trimmed);
      // Extract text outside & inside parentheses e.g. `引导词（Guide Words）`
      final parenMatch =
          RegExp(r'^([^（\(]+)[（\(]([^）\)]+)[）\)]$').firstMatch(trimmed);
      if (parenMatch != null) {
        addCandidate(parenMatch.group(1)!);
        final inner = parenMatch.group(2)!;
        // Ignore explanatory parenthetical examples starting with `如`
        if (!inner.trim().startsWith('如')) {
          addCandidate(inner);
        }
      }
    }
    return variants;
  }

  /// Evaluates each blank slot for [QuestionType.fillBlank] and returns per-slot correctness.
  List<bool> evaluateFillBlankAnswers(List<String> userBlanks) {
    final standards = effectiveBlankAnswers;
    final slotCount = blankSlotCount;
    final results = <bool>[];
    for (var i = 0; i < slotCount; i++) {
      final userVal = i < userBlanks.length ? userBlanks[i].trim() : '';
      if (userVal.isEmpty || i >= standards.length) {
        results.add(false);
        continue;
      }
      final normUser = _normalizeBlankToken(userVal);
      final accepted = _expandBlankVariants(standards[i]);
      results.add(normUser.isNotEmpty && accepted.contains(normUser));
    }
    return results;
  }

  bool checkFillBlankAllCorrect(List<String> userBlanks) {
    final eval = evaluateFillBlankAnswers(userBlanks);
    return eval.isNotEmpty && eval.every((ok) => ok);
  }

  /// Returns `true` if the true/false question's correct answer is 正确, `false` if 错误.
  bool? get trueFalseCorrectValue {
    if (type != QuestionType.trueFalse) return null;
    if (correctOptionLabels.isNotEmpty) {
      final label = correctOptionLabels.first.trim().toUpperCase();
      for (final opt in options) {
        if (opt.label.trim().toUpperCase() == label) {
          final parsed = _parseBoolText(opt.text);
          if (parsed != null) return parsed;
        }
      }
      final direct = _parseBoolText(label);
      if (direct != null) return direct;
      if (label == 'A') return true;
      if (label == 'B') return false;
    }
    return _parseBoolText(answerText);
  }

  static bool? _parseBoolText(String raw) {
    final s = raw
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^(?:正确答案|标准答案|参考答案|答案)\s*[：:]\s*'), '');
    if (s.contains('正确') ||
        s == '对' ||
        s == '√' ||
        s == 'true' ||
        s == 't' ||
        s == 'yes' ||
        s == '是') {
      return true;
    }
    if (s.contains('错误') ||
        s == '错' ||
        s == '×' ||
        s == 'x' ||
        s == 'false' ||
        s == 'f' ||
        s == 'no' ||
        s == '否') {
      return false;
    }
    return null;
  }

  /// Ensures True/False questions always have reliable 2-option representations
  /// even if imported without explicit A/B options.
  List<QuestionOption> get effectiveOptions {
    if (type == QuestionType.trueFalse && options.isEmpty) {
      return const [
        QuestionOption(label: 'A', text: '正确'),
        QuestionOption(label: 'B', text: '错误'),
      ];
    }
    return options;
  }

  static List<AnswerPoint> parsePointsFromText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    final blocks = trimmed
        .split(RegExp(r'\n\s*\n+'))
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();

    // Case 1: Multi-block paragraphs with short first line as title
    if (blocks.length >= 2) {
      final parsedBlocks = <AnswerPoint>[];
      var allMatch = true;
      for (final block in blocks) {
        final lines = block
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (lines.length >= 2 && lines.first.length <= 24) {
          final cleanTitle = lines.first
              .replaceAll(RegExp(r'^[\*\-#\d\.\、\(\)（）①②③④⑤⑥\s]+'), '')
              .replaceAll('**', '')
              .replaceAll(RegExp(r'[：:]$'), '')
              .trim();
          final detail = lines.sublist(1).join('\n').trim();
          if (cleanTitle.isNotEmpty && detail.isNotEmpty) {
            parsedBlocks.add(AnswerPoint(title: cleanTitle, detail: detail));
            continue;
          }
        }
        allMatch = false;
        break;
      }
      if (allMatch && parsedBlocks.isNotEmpty) {
        return parsedBlocks;
      }
    }

    // Case 2: Single lines with "要点标题：具体阐述" or "**要点标题**：具体阐述"
    final lines = trimmed
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length >= 2) {
      final colonPoints = <AnswerPoint>[];
      final colonRegex = RegExp(
        r'^(?:[\d]+[\.\、\)]|\([0-9一二三四五六七八九十]+\)|[①②③④⑤⑥⑦⑧⑨⑩]|[\-\*•])?\s*\*{0,2}([^：:\n]{2,20})\*{0,2}\s*[：:]\s*(.+)$',
      );
      var matchedCount = 0;
      for (final line in lines) {
        final m = colonRegex.firstMatch(line);
        if (m != null) {
          matchedCount++;
          colonPoints.add(
            AnswerPoint(
              title: m.group(1)!.replaceAll('**', '').trim(),
              detail: m.group(2)!.trim(),
            ),
          );
        }
      }
      if (matchedCount == lines.length && colonPoints.isNotEmpty) {
        return colonPoints;
      }
    }

    return const [];
  }

  String get displayAnswerSummary {
    if (type == QuestionType.fillBlank && effectiveBlankAnswers.isNotEmpty) {
      if (effectiveBlankAnswers.length == 1) {
        return effectiveBlankAnswers.first;
      }
      return [
        for (var i = 0; i < effectiveBlankAnswers.length; i++)
          '第 ${i + 1} 空：${effectiveBlankAnswers[i]}',
      ].join('\n');
    }
    if (answerText.trim().isNotEmpty) return answerText.trim();
    if (answerPoints.isNotEmpty) {
      return answerPoints.map((p) => '${p.title}\n${p.detail}').join('\n\n');
    }
    if (correctOptionLabels.isNotEmpty) {
      return correctOptionLabels.join('、');
    }
    return '暂无参考答案';
  }

  bool checkObjectiveAnswer(List<String> selectedLabels) {
    if (!type.isObjective) return false;
    if (type == QuestionType.trueFalse &&
        correctOptionLabels.isEmpty &&
        trueFalseCorrectValue != null) {
      final expectedLabel = trueFalseCorrectValue! ? 'A' : 'B';
      return selectedLabels.length == 1 &&
          selectedLabels.first.trim().toUpperCase() == expectedLabel;
    }
    if (correctOptionLabels.isEmpty) return false;
    final normalizedSelected =
        selectedLabels.map((e) => e.trim().toUpperCase()).toSet();
    final normalizedCorrect =
        correctOptionLabels.map((e) => e.trim().toUpperCase()).toSet();
    return normalizedSelected.length == normalizedCorrect.length &&
        normalizedSelected.containsAll(normalizedCorrect);
  }

  Question copyWith({
    String? id,
    String? deckId,
    String? chapter,
    int? orderIndex,
    QuestionType? type,
    String? stem,
    List<QuestionOption>? options,
    List<String>? correctOptionLabels,
    List<String>? blankAnswers,
    String? answerText,
    List<AnswerPoint>? answerPoints,
    String? explanation,
    String? userNote,
    String? sourceUrl,
    bool? isFavorite,
    MasteryStatus? mastery,
    int? wrongCount,
    int? reviewCount,
    List<String>? lastUserOptions,
    String? lastUserText,
  }) {
    return Question(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      chapter: chapter ?? this.chapter,
      orderIndex: orderIndex ?? this.orderIndex,
      type: type ?? this.type,
      stem: stem ?? this.stem,
      options: options ?? this.options,
      correctOptionLabels: correctOptionLabels ?? this.correctOptionLabels,
      blankAnswers: blankAnswers ?? this.blankAnswers,
      answerText: answerText ?? this.answerText,
      answerPoints: answerPoints ?? this.answerPoints,
      explanation: explanation ?? this.explanation,
      userNote: userNote ?? this.userNote,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      isFavorite: isFavorite ?? this.isFavorite,
      mastery: mastery ?? this.mastery,
      wrongCount: wrongCount ?? this.wrongCount,
      reviewCount: reviewCount ?? this.reviewCount,
      lastUserOptions: lastUserOptions ?? this.lastUserOptions,
      lastUserText: lastUserText ?? this.lastUserText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'deckId': deckId,
        'chapter': chapter,
        'orderIndex': orderIndex,
        'type': type.name,
        'stem': stem,
        'options': options.map((o) => o.toJson()).toList(),
        'correctOptionLabels': correctOptionLabels,
        'blankAnswers': blankAnswers,
        'answerText': answerText,
        'answerPoints': answerPoints.map((p) => p.toJson()).toList(),
        'explanation': explanation,
        'userNote': userNote,
        'sourceUrl': sourceUrl,
        'isFavorite': isFavorite,
        'mastery': mastery.name,
        'wrongCount': wrongCount,
        'reviewCount': reviewCount,
        'lastUserOptions': lastUserOptions,
        'lastUserText': lastUserText,
      };

  factory Question.fromJson(Map<String, dynamic> json) {
    final rawOptions = (json['options'] as List?) ?? const [];
    final rawPoints = (json['answerPoints'] as List?) ?? const [];
    final rawCorrect = (json['correctOptionLabels'] as List?) ?? const [];
    final rawBlanks = (json['blankAnswers'] as List?) ?? const [];
    final rawLastOpts = (json['lastUserOptions'] as List?) ?? const [];

    return Question(
      id: (json['id'] ?? '').toString(),
      deckId: (json['deckId'] ?? '').toString(),
      chapter: (json['chapter'] ?? '默认章节').toString(),
      orderIndex: (json['orderIndex'] is int)
          ? json['orderIndex'] as int
          : int.tryParse('${json['orderIndex'] ?? 0}') ?? 0,
      type: QuestionType.fromString((json['type'] ?? 'thinking').toString()),
      stem: (json['stem'] ?? '').toString(),
      options: rawOptions
          .whereType<Map>()
          .map((m) => QuestionOption.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      correctOptionLabels: rawCorrect.map((e) => e.toString()).toList(),
      blankAnswers: rawBlanks
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      answerText: (json['answerText'] ?? '').toString(),
      answerPoints: rawPoints
          .whereType<Map>()
          .map((m) => AnswerPoint.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      explanation: (json['explanation'] ?? '').toString(),
      userNote: (json['userNote'] ?? '').toString(),
      sourceUrl: (json['sourceUrl'] ?? '').toString(),
      isFavorite: json['isFavorite'] == true,
      mastery: MasteryStatus.fromString((json['mastery'] ?? 'unseen').toString()),
      wrongCount: (json['wrongCount'] is int)
          ? json['wrongCount'] as int
          : int.tryParse('${json['wrongCount'] ?? 0}') ?? 0,
      reviewCount: (json['reviewCount'] is int)
          ? json['reviewCount'] as int
          : int.tryParse('${json['reviewCount'] ?? 0}') ?? 0,
      lastUserOptions: rawLastOpts.map((e) => e.toString()).toList(),
      lastUserText: (json['lastUserText'] ?? '').toString(),
    );
  }

  String toJsonString() => jsonEncode(toJson());
}
