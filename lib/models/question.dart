import 'dart:convert';

enum QuestionType {
  singleChoice('单选题'),
  multipleChoice('多选题'),
  trueFalse('判断题'),
  fillBlank('填空题'),
  shortAnswer('简答题'),
  thinking('思考题'),
  termDefinition('名词解释');

  final String label;
  const QuestionType(this.label);

  bool get isObjective =>
      this == QuestionType.singleChoice ||
      this == QuestionType.multipleChoice ||
      this == QuestionType.trueFalse;

  static QuestionType fromString(String raw) {
    final s = raw.trim().toLowerCase();
    for (final t in QuestionType.values) {
      if (t.name.toLowerCase() == s || t.label == raw.trim()) {
        return t;
      }
    }
    if (s.contains('单选') || s == 'single') return QuestionType.singleChoice;
    if (s.contains('多选') || s == 'multi' || s == 'multiple') {
      return QuestionType.multipleChoice;
    }
    if (s.contains('判断') || s.contains('是非') || s == 'tf' || s == 'bool') {
      return QuestionType.trueFalse;
    }
    if (s.contains('填空') || s == 'fill') return QuestionType.fillBlank;
    if (s.contains('名词') || s == 'term') return QuestionType.termDefinition;
    if (s.contains('思考') || s == 'thinking') return QuestionType.thinking;
    if (s.contains('简答') || s.contains('问答') || s.contains('论述')) {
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
  final String id;
  final String deckId;
  final String chapter;
  final int orderIndex;
  final QuestionType type;
  final String stem;
  final List<QuestionOption> options;
  final List<String> correctOptionLabels;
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
        if (lines.length >= 2 && lines.first.length <= 22) {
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
        r'^(?:[\d]+[\.\、\)]|\([0-9一二三四五六七八九十]+\)|[①②③④⑤⑥⑦⑧⑨⑩]|[\-\*•])?\s*\*{0,2}([^：:\n]{2,18})\*{0,2}\s*[：:]\s*(.+)$',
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
    if (!type.isObjective || correctOptionLabels.isEmpty) return false;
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
