import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/sample_decks.dart';
import '../models/app_settings.dart';
import '../models/deck.dart';
import '../models/question.dart';

class AppStateController extends ChangeNotifier {
  static const String _boxName = 'qingti_storage_v1';
  static const String _decksKey = 'decks_json';
  static const String _settingsKey = 'settings_json';
  static const String _initializedKey = 'seeded_sample_v1';

  Box<String>? _box;
  bool _initialized = false;
  List<StudyDeck> _decks = [];
  AppSettings _settings = const AppSettings();

  bool get isInitialized => _initialized;
  List<StudyDeck> get decks => List.unmodifiable(_decks);
  AppSettings get settings => _settings;

  List<Question> get allFavoriteQuestions => _decks
      .expand((d) => d.questions)
      .where((q) => q.isFavorite)
      .toList(growable: false);

  List<Question> get allWrongQuestions => _decks
      .expand((d) => d.questions)
      .where((q) => q.mastery == MasteryStatus.wrong)
      .toList(growable: false);

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Hive.initFlutter();
      _box = await Hive.openBox<String>(_boxName);
      _loadFromBox();
    } catch (_) {
      // Fallback in unit test environments where Hive.initFlutter isn't bound
      _decks = [SampleDecks.buildPharmaSafetyDeck()];
      _settings = const AppSettings();
    }
    _initialized = true;
    notifyListeners();
  }

  /// For pure unit tests without platform channels
  void initializeInMemory({
    List<StudyDeck>? initialDecks,
    AppSettings? initialSettings,
  }) {
    _decks = initialDecks ?? [SampleDecks.buildPharmaSafetyDeck()];
    _settings = initialSettings ?? const AppSettings();
    _initialized = true;
    notifyListeners();
  }

  void _loadFromBox() {
    final box = _box;
    if (box == null) return;

    final rawSettings = box.get(_settingsKey);
    if (rawSettings != null && rawSettings.isNotEmpty) {
      try {
        _settings = AppSettings.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawSettings) as Map),
        );
      } catch (_) {
        _settings = const AppSettings();
      }
    }

    final rawDecks = box.get(_decksKey);
    if (rawDecks != null && rawDecks.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDecks) as List;
        _decks = decoded
            .whereType<Map>()
            .map((m) => StudyDeck.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      } catch (_) {
        _decks = [];
      }
    }

    final seeded = box.get(_initializedKey) == 'true';
    if (_decks.isEmpty && !seeded) {
      _decks = [SampleDecks.buildPharmaSafetyDeck()];
      box.put(_initializedKey, 'true');
      _persistDecks();
    }
  }

  Future<void> _persistDecks() async {
    final box = _box;
    if (box == null) return;
    await box.put(
      _decksKey,
      jsonEncode(_decks.map((d) => d.toJson()).toList()),
    );
  }

  Future<void> _persistSettings() async {
    final box = _box;
    if (box == null) return;
    await box.put(_settingsKey, jsonEncode(_settings.toJson()));
  }

  StudyDeck? getDeckById(String deckId) {
    for (final d in _decks) {
      if (d.id == deckId) return d;
    }
    return null;
  }

  Future<void> updateSettings(AppSettings newSettings) async {
    _settings = newSettings;
    notifyListeners();
    await _persistSettings();
  }

  Future<void> addDeck(StudyDeck deck) async {
    final normalizedQuestions = <Question>[];
    for (var i = 0; i < deck.questions.length; i++) {
      final q = deck.questions[i];
      normalizedQuestions.add(
        q.copyWith(
          deckId: deck.id,
          orderIndex: i,
          id: q.id.trim().isEmpty ? '${deck.id}_q_$i' : q.id,
        ),
      );
    }
    final normalizedDeck = deck.copyWith(
      questions: normalizedQuestions,
      updatedAt: DateTime.now(),
    );
    _decks = [normalizedDeck, ..._decks.where((d) => d.id != deck.id)];
    notifyListeners();
    await _persistDecks();
  }

  Future<void> appendQuestionsToDeck(
    String deckId,
    List<Question> newQuestions,
  ) async {
    final index = _decks.indexWhere((d) => d.id == deckId);
    if (index < 0 || newQuestions.isEmpty) return;
    final deck = _decks[index];
    final startIdx = deck.questions.length;
    final normalized = <Question>[];
    for (var i = 0; i < newQuestions.length; i++) {
      final q = newQuestions[i];
      normalized.add(
        q.copyWith(
          deckId: deckId,
          orderIndex: startIdx + i,
          id: q.id.trim().isEmpty
              ? '${deckId}_q_${DateTime.now().microsecondsSinceEpoch}_$i'
              : q.id,
        ),
      );
    }
    final updated = deck.copyWith(
      questions: [...deck.questions, ...normalized],
      updatedAt: DateTime.now(),
    );
    _decks = [..._decks]..[index] = updated;
    notifyListeners();
    await _persistDecks();
  }

  Future<void> updateDeckMeta({
    required String deckId,
    String? title,
    String? subtitle,
    String? category,
    int? lastQuestionIndex,
    bool? preferMemorizeMode,
  }) async {
    final index = _decks.indexWhere((d) => d.id == deckId);
    if (index < 0) return;
    final deck = _decks[index];
    final updated = deck.copyWith(
      title: title ?? deck.title,
      subtitle: subtitle ?? deck.subtitle,
      category: category ?? deck.category,
      lastQuestionIndex: lastQuestionIndex ?? deck.lastQuestionIndex,
      preferMemorizeMode: preferMemorizeMode ?? deck.preferMemorizeMode,
      updatedAt: DateTime.now(),
    );
    _decks = [..._decks]..[index] = updated;
    notifyListeners();
    await _persistDecks();
  }

  Future<void> deleteDeck(String deckId) async {
    _decks = _decks.where((d) => d.id != deckId).toList();
    notifyListeners();
    await _persistDecks();
  }

  Future<void> restoreSampleDeck() async {
    await addDeck(SampleDecks.buildPharmaSafetyDeck());
  }

  Future<void> updateQuestion(Question updatedQuestion) async {
    final deckIndex = _decks.indexWhere((d) => d.id == updatedQuestion.deckId);
    if (deckIndex < 0) return;
    final deck = _decks[deckIndex];
    final qIndex = deck.questions.indexWhere((q) => q.id == updatedQuestion.id);
    if (qIndex < 0) return;

    final updatedQuestions = [...deck.questions]..[qIndex] = updatedQuestion;
    final updatedDeck = deck.copyWith(
      questions: updatedQuestions,
      updatedAt: DateTime.now(),
    );
    _decks = [..._decks]..[deckIndex] = updatedDeck;
    notifyListeners();
    await _persistDecks();
  }

  Future<void> deleteQuestion(String deckId, String questionId) async {
    final deckIndex = _decks.indexWhere((d) => d.id == deckId);
    if (deckIndex < 0) return;
    final deck = _decks[deckIndex];
    final remaining =
        deck.questions.where((q) => q.id != questionId).toList();
    for (var i = 0; i < remaining.length; i++) {
      remaining[i] = remaining[i].copyWith(orderIndex: i);
    }
    final safeLastIndex = remaining.isEmpty
        ? 0
        : deck.lastQuestionIndex.clamp(0, remaining.length - 1);
    _decks = [..._decks]
      ..[deckIndex] = deck.copyWith(
        questions: remaining,
        lastQuestionIndex: safeLastIndex,
        updatedAt: DateTime.now(),
      );
    notifyListeners();
    await _persistDecks();
  }

  Future<void> toggleFavorite(Question question) async {
    await updateQuestion(question.copyWith(isFavorite: !question.isFavorite));
  }

  Future<void> recordAnswer({
    required Question question,
    required MasteryStatus mastery,
    List<String>? userOptions,
    String? userText,
  }) async {
    final isWrong = mastery == MasteryStatus.wrong;
    await updateQuestion(
      question.copyWith(
        mastery: mastery,
        wrongCount: isWrong ? question.wrongCount + 1 : question.wrongCount,
        reviewCount: question.reviewCount + 1,
        lastUserOptions: userOptions ?? question.lastUserOptions,
        lastUserText: userText ?? question.lastUserText,
      ),
    );
  }

  Future<void> resetDeckProgress(String deckId) async {
    final deckIndex = _decks.indexWhere((d) => d.id == deckId);
    if (deckIndex < 0) return;
    final deck = _decks[deckIndex];
    final resetQuestions = deck.questions
        .map(
          (q) => q.copyWith(
            mastery: MasteryStatus.unseen,
            lastUserOptions: const [],
            lastUserText: '',
            reviewCount: 0,
          ),
        )
        .toList();
    _decks = [..._decks]
      ..[deckIndex] = deck.copyWith(
        questions: resetQuestions,
        lastQuestionIndex: 0,
        updatedAt: DateTime.now(),
      );
    notifyListeners();
    await _persistDecks();
  }
}
