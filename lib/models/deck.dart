import 'question.dart';

class StudyDeck {
  final String id;
  final String title;
  final String subtitle;
  final String category;
  final int lastQuestionIndex;
  final bool preferMemorizeMode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Question> questions;

  const StudyDeck({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.category = '我的题库',
    this.lastQuestionIndex = 0,
    this.preferMemorizeMode = true,
    required this.createdAt,
    required this.updatedAt,
    this.questions = const [],
  });

  List<String> get chapters {
    final seen = <String>{};
    final result = <String>[];
    for (final q in questions) {
      final c = q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim();
      if (seen.add(c)) {
        result.add(c);
      }
    }
    return result;
  }

  int get favoriteCount => questions.where((q) => q.isFavorite).length;

  int get wrongCount =>
      questions.where((q) => q.mastery == MasteryStatus.wrong).length;

  int get masteredCount =>
      questions.where((q) => q.mastery == MasteryStatus.mastered).length;

  int get studiedCount =>
      questions.where((q) => q.mastery != MasteryStatus.unseen).length;

  double get masteryRatio =>
      questions.isEmpty ? 0.0 : masteredCount / questions.length;

  StudyDeck copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? category,
    int? lastQuestionIndex,
    bool? preferMemorizeMode,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<Question>? questions,
  }) {
    return StudyDeck(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      category: category ?? this.category,
      lastQuestionIndex: lastQuestionIndex ?? this.lastQuestionIndex,
      preferMemorizeMode: preferMemorizeMode ?? this.preferMemorizeMode,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      questions: questions ?? this.questions,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'category': category,
        'lastQuestionIndex': lastQuestionIndex,
        'preferMemorizeMode': preferMemorizeMode,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'questions': questions.map((q) => q.toJson()).toList(),
      };

  factory StudyDeck.fromJson(Map<String, dynamic> json) {
    final rawQuestions = (json['questions'] as List?) ?? const [];
    final now = DateTime.now();
    return StudyDeck(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '未命名题库').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      category: (json['category'] ?? '我的题库').toString(),
      lastQuestionIndex: (json['lastQuestionIndex'] is int)
          ? json['lastQuestionIndex'] as int
          : int.tryParse('${json['lastQuestionIndex'] ?? 0}') ?? 0,
      preferMemorizeMode: json['preferMemorizeMode'] != false,
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}') ?? now,
      updatedAt: DateTime.tryParse('${json['updatedAt'] ?? ''}') ?? now,
      questions: rawQuestions
          .whereType<Map>()
          .map((m) => Question.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}
