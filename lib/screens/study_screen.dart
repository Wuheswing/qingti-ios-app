import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/deck.dart';
import '../models/question.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/answer_sheet_modal.dart';
import '../widgets/question_search_sheet.dart';
import '../widgets/study_question_card.dart';
import '../widgets/study_question_editor_dialog.dart';
import '../widgets/study_tools_sheet.dart';

class StudyScreen extends StatefulWidget {
  final AppStateController appState;
  final String? deckId;
  final List<String>? customQuestionIds;
  final String? customTitle;
  final int? initialIndex;
  final bool? initialMemorizeMode;

  const StudyScreen({
    super.key,
    required this.appState,
    this.deckId,
    this.customQuestionIds,
    this.customTitle,
    this.initialIndex,
    this.initialMemorizeMode,
  });

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  late bool _isMemorizeMode;
  late int _currentIndex;
  late PageController _pageController;

  String? _selectedChapter;
  QuestionType? _selectedTypeFilter;
  StudyScopeFilter _scopeFilter = StudyScopeFilter.all;
  bool _isRandomOrder = false;
  List<String> _shuffledIds = [];

  final Set<String> _tempRevealedIds = {};
  final Map<String, QuizAttemptState> _quizStates = {};
  Timer? _autoNextTimer;

  @override
  void initState() {
    super.initState();
    final deck = widget.deckId != null
        ? widget.appState.getDeckById(widget.deckId!)
        : null;
    _isMemorizeMode =
        widget.initialMemorizeMode ?? deck?.preferMemorizeMode ?? true;

    final questions = _resolveQuestions();
    final rawStart = widget.initialIndex ?? deck?.lastQuestionIndex ?? 0;
    _currentIndex = questions.isEmpty
        ? 0
        : rawStart.clamp(0, questions.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _autoNextTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  StudyDeck? get _liveDeck =>
      widget.deckId != null ? widget.appState.getDeckById(widget.deckId!) : null;

  List<Question> _baseQuestions() {
    if (widget.customQuestionIds != null) {
      final byId = <String, Question>{};
      for (final d in widget.appState.decks) {
        for (final q in d.questions) {
          byId[q.id] = q;
        }
      }
      return widget.customQuestionIds!
          .map((id) => byId[id])
          .whereType<Question>()
          .toList();
    }
    return _liveDeck?.questions ?? const [];
  }

  List<String> _availableChapters(List<Question> base) {
    final seen = <String>{};
    final list = <String>[];
    for (final q in base) {
      final ch = q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim();
      if (seen.add(ch)) list.add(ch);
    }
    return list;
  }

  Map<QuestionType, int> _availableTypeCounts(List<Question> base) {
    final counts = <QuestionType, int>{};
    for (final q in base) {
      counts[q.type] = (counts[q.type] ?? 0) + 1;
    }
    return counts;
  }

  List<Question> _resolveQuestions() {
    final base = _baseQuestions();
    var filtered = base.where((q) {
      if (_selectedChapter != null) {
        final ch = q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim();
        if (ch != _selectedChapter) return false;
      }
      if (_selectedTypeFilter != null && q.type != _selectedTypeFilter) {
        return false;
      }
      switch (_scopeFilter) {
        case StudyScopeFilter.all:
          return true;
        case StudyScopeFilter.wrongOnly:
          return q.mastery == MasteryStatus.wrong;
        case StudyScopeFilter.favoriteOnly:
          return q.isFavorite;
      }
    }).toList();

    if (_isRandomOrder && filtered.length > 1) {
      final orderMap = <String, int>{};
      for (var i = 0; i < _shuffledIds.length; i++) {
        orderMap[_shuffledIds[i]] = i;
      }
      filtered.sort((a, b) {
        final ia = orderMap[a.id] ?? 999999;
        final ib = orderMap[b.id] ?? 999999;
        return ia.compareTo(ib);
      });
    }
    return filtered;
  }

  void _setMode(bool memorize) {
    if (_isMemorizeMode == memorize) return;
    _autoNextTimer?.cancel();
    setState(() {
      _isMemorizeMode = memorize;
    });
    if (widget.deckId != null) {
      widget.appState.updateDeckMeta(
        deckId: widget.deckId!,
        preferMemorizeMode: memorize,
      );
    }
  }

  void _jumpToIndex(int index, List<Question> questions, {bool animate = false}) {
    if (questions.isEmpty) return;
    _autoNextTimer?.cancel();
    final target = index.clamp(0, questions.length - 1);
    setState(() {
      _currentIndex = target;
    });
    if (_pageController.hasClients) {
      if (animate) {
        _pageController.animateToPage(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _pageController.jumpToPage(target);
      }
    }
    _persistDeckLastQuestion(questions[target]);
  }

  void _persistDeckLastQuestion(Question current) {
    final deck = _liveDeck;
    if (deck == null) return;
    final idxInDeck = deck.questions.indexWhere((q) => q.id == current.id);
    if (idxInDeck >= 0 && idxInDeck != deck.lastQuestionIndex) {
      widget.appState.updateDeckMeta(
        deckId: deck.id,
        lastQuestionIndex: idxInDeck,
      );
    }
  }

  void _goPrevious(List<Question> questions) {
    if (questions.isEmpty) return;
    if (_currentIndex <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('已经是第一题'),
            duration: Duration(milliseconds: 1200),
          ),
        );
      return;
    }
    _jumpToIndex(_currentIndex - 1, questions);
  }

  void _goNext(List<Question> questions) {
    if (questions.isEmpty) return;
    if (_currentIndex >= questions.length - 1) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('已经是最后一题'),
            duration: Duration(milliseconds: 1200),
          ),
        );
      return;
    }
    _jumpToIndex(_currentIndex + 1, questions);
  }

  void _scheduleAutoNextIfEnabled(List<Question> questions) {
    if (!widget.appState.settings.autoNextOnCorrect) return;
    if (_currentIndex >= questions.length - 1) return;
    _autoNextTimer?.cancel();
    _autoNextTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted) return;
      final latest = _resolveQuestions();
      if (_currentIndex < latest.length - 1) {
        _jumpToIndex(_currentIndex + 1, latest, animate: true);
      }
    });
  }

  void _handleObjectiveOptionTap(
    Question question,
    String label,
    List<Question> questions,
  ) {
    final current = _quizStates[question.id] ?? const QuizAttemptState();
    if (current.isSubmitted) return;

    if (question.type == QuestionType.multipleChoice) {
      final upper = label.toUpperCase();
      final nextSelected = [...current.selectedOptions];
      if (nextSelected.any((e) => e.toUpperCase() == upper)) {
        nextSelected.removeWhere((e) => e.toUpperCase() == upper);
      } else {
        nextSelected.add(upper);
      }
      setState(() {
        _quizStates[question.id] = current.copyWith(
          selectedOptions: nextSelected,
        );
      });
      return;
    }

    // Single choice or True/False -> judge immediately
    final selected = [label.toUpperCase()];
    final isCorrect = question.checkObjectiveAnswer(selected);
    final mastery = isCorrect ? MasteryStatus.mastered : MasteryStatus.wrong;
    setState(() {
      _quizStates[question.id] = current.copyWith(
        selectedOptions: selected,
        isSubmitted: true,
        isRevealed: true,
        ratedMastery: mastery,
      );
    });
    widget.appState.recordAnswer(
      question: question,
      mastery: mastery,
      userOptions: selected,
    );
    if (isCorrect) {
      _scheduleAutoNextIfEnabled(questions);
    }
  }

  void _handleSubmitMultipleChoice(Question question, List<Question> questions) {
    final current = _quizStates[question.id] ?? const QuizAttemptState();
    if (current.isSubmitted || current.selectedOptions.isEmpty) return;

    final isCorrect = question.checkObjectiveAnswer(current.selectedOptions);
    final mastery = isCorrect ? MasteryStatus.mastered : MasteryStatus.wrong;
    setState(() {
      _quizStates[question.id] = current.copyWith(
        isSubmitted: true,
        isRevealed: true,
        ratedMastery: mastery,
      );
    });
    widget.appState.recordAnswer(
      question: question,
      mastery: mastery,
      userOptions: current.selectedOptions,
    );
    if (isCorrect) {
      _scheduleAutoNextIfEnabled(questions);
    }
  }

  void _handleSelfRate(
    Question question,
    MasteryStatus mastery,
    List<Question> questions,
  ) {
    final current = _quizStates[question.id] ?? const QuizAttemptState();
    setState(() {
      _quizStates[question.id] = current.copyWith(
        isRevealed: true,
        ratedMastery: mastery,
      );
    });
    final userText = question.type == QuestionType.fillBlank &&
            current.blankInputs.isNotEmpty
        ? current.blankInputs.join('；')
        : current.draftText;
    widget.appState.recordAnswer(
      question: question,
      mastery: mastery,
      userText: userText,
    );
    if (mastery == MasteryStatus.mastered) {
      _scheduleAutoNextIfEnabled(questions);
    }
  }

  void _handleBlankInputsChanged(Question question, List<String> inputs) {
    final current = _quizStates[question.id] ?? const QuizAttemptState();
    setState(() {
      _quizStates[question.id] = current.copyWith(blankInputs: inputs);
    });
  }

  void _handleSubmitFillBlank(Question question, List<Question> questions) {
    final current = _quizStates[question.id] ?? const QuizAttemptState();
    if (current.isSubmitted) return;

    final slotCount = question.blankSlotCount;
    final normalizedInputs = List<String>.generate(
      slotCount,
      (i) => i < current.blankInputs.length ? current.blankInputs[i].trim() : '',
    );
    final results = question.evaluateFillBlankAnswers(normalizedInputs);
    final allCorrect = results.isNotEmpty && results.every((ok) => ok);
    final mastery = allCorrect ? MasteryStatus.mastered : MasteryStatus.wrong;

    setState(() {
      _quizStates[question.id] = current.copyWith(
        blankInputs: normalizedInputs,
        blankResults: results,
        isSubmitted: true,
        isRevealed: true,
        ratedMastery: mastery,
      );
    });
    widget.appState.recordAnswer(
      question: question,
      mastery: mastery,
      userText: normalizedInputs.join('；'),
    );
    if (allCorrect) {
      _scheduleAutoNextIfEnabled(questions);
    }
  }

  void _openWebSearchForQuestion(Question question, bool isWideScreen) {
    if (isWideScreen) {
      if (!widget.appState.settings.ipadShowSidePanel) {
        widget.appState.updateSettings(
          widget.appState.settings.copyWith(ipadShowSidePanel: true),
        );
      } else {
        showQuestionSearchSheet(
          context: context,
          question: question,
          appState: widget.appState,
        );
      }
    } else {
      showQuestionSearchSheet(
        context: context,
        question: question,
        appState: widget.appState,
      );
    }
  }

  Future<void> _showQuickChapterSelector(List<String> chapters) async {
    if (chapters.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Text(
                  '快速切换章节',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(Icons.layers_outlined),
                title: const Text('全部章节'),
                trailing: _selectedChapter == null
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _applyChapterFilter(null);
                },
              ),
              for (final ch in chapters)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(ch),
                  trailing: _selectedChapter == ch
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _applyChapterFilter(ch);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _applyChapterFilter(String? chapter) {
    setState(() {
      _selectedChapter = chapter;
      _currentIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    });
  }

  void _applyTypeFilter(QuestionType? type) {
    setState(() {
      _selectedTypeFilter = type;
      _currentIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    });
  }

  void _applyScopeFilter(StudyScopeFilter scope) {
    setState(() {
      _scopeFilter = scope;
      _currentIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    });
  }

  void _applyRandomOrder(bool enabled) {
    final baseIds = _baseQuestions().map((q) => q.id).toList();
    if (enabled) {
      baseIds.shuffle(Random());
    }
    setState(() {
      _isRandomOrder = enabled;
      _shuffledIds = baseIds;
      _currentIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    });
  }

  Future<void> _editUserNote(Question question) async {
    final ctrl = TextEditingController(text: question.userNote);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('个人笔记'),
        content: SingleChildScrollView(
          child: TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 3,
            maxLines: 7,
            decoration: const InputDecoration(
              hintText: '记录记忆口诀、易错点或课堂补充笔记...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          if (question.userNote.trim().isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(''),
              style: TextButton.styleFrom(foregroundColor: AppColors.errorCoral),
              child: const Text('清空'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null) {
      await widget.appState.updateQuestion(question.copyWith(userNote: saved));
    }
  }

  Future<void> _createNewQuestion(List<String> chapters) async {
    final targetDeckId =
        widget.deckId ??
        (_baseQuestions().isNotEmpty ? _baseQuestions().first.deckId : null);
    if (targetDeckId == null) return;

    final created = await showStudyQuestionEditorDialog(
      context: context,
      deckId: targetDeckId,
      suggestedChapters: chapters,
    );
    if (created != null) {
      await widget.appState.appendQuestionsToDeck(targetDeckId, [created]);
      if (!mounted) return;
      final updatedList = _resolveQuestions();
      if (updatedList.isNotEmpty) {
        _jumpToIndex(updatedList.length - 1, updatedList);
      }
    }
  }

  Future<void> _editCurrentQuestion(
    Question current,
    List<String> chapters,
  ) async {
    final edited = await showStudyQuestionEditorDialog(
      context: context,
      deckId: current.deckId,
      existingQuestion: current,
      suggestedChapters: chapters,
    );
    if (edited != null) {
      await widget.appState.updateQuestion(edited);
    }
  }

  Future<void> _deleteCurrentQuestion(Question current) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本题'),
        content: const Text('确认从题库中永久删除这道题目吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorCoral,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.appState.deleteQuestion(current.deckId, current.id);
    }
  }

  KeyEventResult _handleKeyEvent(
    KeyEvent event,
    List<Question> questions,
    Question? currentQuestion,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final primaryFocus = FocusManager.instance.primaryFocus;
    final focusedContext = primaryFocus?.context;
    if (focusedContext != null) {
      bool inEditable = focusedContext.widget is EditableText;
      if (!inEditable) {
        focusedContext.visitAncestorElements((element) {
          if (element.widget is EditableText) {
            inEditable = true;
            return false;
          }
          return true;
        });
      }
      if (inEditable) return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goPrevious(questions);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goNext(questions);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space &&
        currentQuestion != null) {
      if (_isMemorizeMode) {
        if (widget.appState.settings.maskAnswerInMemorize) {
          setState(() {
            if (_tempRevealedIds.contains(currentQuestion.id)) {
              _tempRevealedIds.remove(currentQuestion.id);
            } else {
              _tempRevealedIds.add(currentQuestion.id);
            }
          });
          return KeyEventResult.handled;
        }
      } else {
        final qState =
            _quizStates[currentQuestion.id] ?? const QuizAttemptState();
        if (!currentQuestion.type.isObjective && !qState.isRevealed) {
          setState(() {
            _quizStates[currentQuestion.id] = qState.copyWith(isRevealed: true);
          });
          return KeyEventResult.handled;
        }
        if (currentQuestion.type == QuestionType.multipleChoice &&
            !qState.isSubmitted &&
            qState.selectedOptions.isNotEmpty) {
          _handleSubmitMultipleChoice(currentQuestion, questions);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bgColor =
            isDark ? AppColors.darkBackground : AppColors.lightBackground;
        final primaryGreen =
            isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
        final textPrimary =
            isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
        final textSecondary =
            isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
        final dividerColor =
            isDark ? AppColors.darkDivider : AppColors.divider;

        final baseQuestions = _baseQuestions();
        final chapters = _availableChapters(baseQuestions);
        final typeCounts = _availableTypeCounts(baseQuestions);
        final questions = _resolveQuestions();
        final safeIndex = questions.isEmpty
            ? 0
            : _currentIndex.clamp(0, questions.length - 1);
        final currentQuestion =
            questions.isEmpty ? null : questions[safeIndex];

        final screenWidth = MediaQuery.sizeOf(context).width;
        final isWideScreen = screenWidth >= 920;
        final showRightPane = isWideScreen &&
            widget.appState.settings.ipadShowSidePanel &&
            currentQuestion != null;

        final hasActiveFilter = _selectedChapter != null ||
            _selectedTypeFilter != null ||
            _scopeFilter != StudyScopeFilter.all ||
            _isRandomOrder;

        return Focus(
          autofocus: true,
          onKeyEvent: (_, event) =>
              _handleKeyEvent(event, questions, currentQuestion),
          child: Scaffold(
            backgroundColor: bgColor,
            body: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        // 1. Top Navigation Bar (1:1 matching reference screenshot)
                        _buildTopBar(
                          context: context,
                          isDark: isDark,
                          primaryGreen: primaryGreen,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                          currentQuestion: currentQuestion,
                          chapters: chapters,
                          typeCounts: typeCounts,
                          isWideScreen: isWideScreen,
                        ),

                        // 2. Progress Info Section (1:1 matching reference screenshot)
                        if (currentQuestion != null)
                          _buildProgressHeader(
                            isDark: isDark,
                            primaryGreen: primaryGreen,
                            textSecondary: textSecondary,
                            safeIndex: safeIndex,
                            totalCount: questions.length,
                            chapter: currentQuestion.chapter,
                            chapters: chapters,
                            hasActiveFilter: hasActiveFilter,
                          ),

                        // 3. Swipeable Question Content Area
                        Expanded(
                          child: questions.isEmpty
                              ? _buildEmptyQuestionsView(
                                  isDark: isDark,
                                  primaryGreen: primaryGreen,
                                  hasActiveFilter: hasActiveFilter,
                                  chapters: chapters,
                                )
                              : PageView.builder(
                                  controller: _pageController,
                                  itemCount: questions.length,
                                  onPageChanged: (idx) {
                                    _autoNextTimer?.cancel();
                                    setState(() {
                                      _currentIndex = idx;
                                    });
                                    _persistDeckLastQuestion(questions[idx]);
                                  },
                                  itemBuilder: (context, index) {
                                    final q = questions[index];
                                    final qState =
                                        _quizStates[q.id] ??
                                        const QuizAttemptState();
                                    final isMasked =
                                        widget
                                            .appState
                                            .settings
                                            .maskAnswerInMemorize &&
                                        !_tempRevealedIds.contains(q.id);

                                    return StudyQuestionCard(
                                      key: ValueKey(q.id),
                                      question: q,
                                      isMemorizeMode: _isMemorizeMode,
                                      isAnswerMasked: isMasked,
                                      quizState: qState,
                                      onToggleTempReveal: () {
                                        if (!widget
                                            .appState
                                            .settings
                                            .maskAnswerInMemorize) {
                                          widget.appState.updateSettings(
                                            widget.appState.settings.copyWith(
                                              maskAnswerInMemorize: true,
                                            ),
                                          );
                                          return;
                                        }
                                        setState(() {
                                          if (_tempRevealedIds.contains(q.id)) {
                                            _tempRevealedIds.remove(q.id);
                                          } else {
                                            _tempRevealedIds.add(q.id);
                                          }
                                        });
                                      },
                                      onTapObjectiveOption: (label) =>
                                          _handleObjectiveOptionTap(
                                            q,
                                            label,
                                            questions,
                                          ),
                                      onSubmitMultipleChoice: () =>
                                          _handleSubmitMultipleChoice(
                                            q,
                                            questions,
                                          ),
                                      onRevealSubjectiveAnswer: () {
                                        final latest =
                                            _quizStates[q.id] ??
                                            const QuizAttemptState();
                                        setState(() {
                                          _quizStates[q.id] = latest.copyWith(
                                            isRevealed: true,
                                          );
                                        });
                                      },
                                      onDraftTextChanged: (txt) {
                                        final latest =
                                            _quizStates[q.id] ??
                                            const QuizAttemptState();
                                        _quizStates[q.id] = latest.copyWith(
                                          draftText: txt,
                                        );
                                      },
                                      onBlankInputsChanged: (inputs) =>
                                          _handleBlankInputsChanged(q, inputs),
                                      onSubmitFillBlank: () =>
                                          _handleSubmitFillBlank(q, questions),
                                      onSelfRateMastery: (mastery) =>
                                          _handleSelfRate(
                                            q,
                                            mastery,
                                            questions,
                                          ),
                                      onResetQuizAttempt: () {
                                        setState(() {
                                          _quizStates.remove(q.id);
                                        });
                                      },
                                      onOpenWebSearch: () =>
                                          _openWebSearchForQuestion(
                                            q,
                                            isWideScreen,
                                          ),
                                      onEditNote: () => _editUserNote(q),
                                    );
                                  },
                                ),
                        ),

                        // 4. Bottom Fixed 4-Column Action Bar (1:1 matching reference screenshot)
                        _buildBottomActionBar(
                          isDark: isDark,
                          primaryGreen: primaryGreen,
                          textSecondary: textSecondary,
                          dividerColor: dividerColor,
                          questions: questions,
                          safeIndex: safeIndex,
                          currentQuestion: currentQuestion,
                        ),
                      ],
                    ),
                  ),

                  // 5. iPad Wide Landscape Right Split Search Pane (>= 920px)
                  if (showRightPane) ...[
                    VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                    SizedBox(
                      width: (screenWidth * 0.37).clamp(340.0, 440.0),
                      child: Column(
                        children: [
                          Container(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: dividerColor),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.travel_explore_rounded,
                                  size: 19,
                                  color: primaryGreen,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    '联网搜题与延伸解析',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: '收起右侧检索栏',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    widget.appState.updateSettings(
                                      widget.appState.settings.copyWith(
                                        ipadShowSidePanel: false,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: QuestionSearchPanel(
                              question: currentQuestion,
                              appState: widget.appState,
                              isEmbeddedPane: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar({
    required BuildContext context,
    required bool isDark,
    required Color primaryGreen,
    required Color textPrimary,
    required Color textSecondary,
    required Question? currentQuestion,
    required List<String> chapters,
    required Map<QuestionType, int> typeCounts,
    required bool isWideScreen,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 30,
              color: textPrimary,
            ),
            tooltip: '返回',
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModeTabItem(
                      label: '答题模式',
                      isSelected: !_isMemorizeMode,
                      primaryGreen: primaryGreen,
                      unselectedColor: textSecondary,
                      onTap: () => _setMode(false),
                    ),
                    const SizedBox(width: 44),
                    _ModeTabItem(
                      label: '背题模式',
                      isSelected: _isMemorizeMode,
                      primaryGreen: primaryGreen,
                      unselectedColor: textSecondary,
                      onTap: () => _setMode(true),
                    ),
                  ],
                ),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              showStudyToolsSheet(
                context: context,
                appState: widget.appState,
                currentQuestion: currentQuestion,
                availableChapters: chapters,
                selectedChapter: _selectedChapter,
                availableTypeCounts: typeCounts,
                selectedTypeFilter: _selectedTypeFilter,
                scopeFilter: _scopeFilter,
                isRandomOrder: _isRandomOrder,
                isWideScreen: isWideScreen,
                onOpenWebSearch: () {
                  if (currentQuestion != null) {
                    _openWebSearchForQuestion(currentQuestion, isWideScreen);
                  }
                },
                onSelectChapter: _applyChapterFilter,
                onSelectTypeFilter: _applyTypeFilter,
                onSelectScope: _applyScopeFilter,
                onToggleRandom: _applyRandomOrder,
                onCreateQuestion: widget.customQuestionIds == null
                    ? () => _createNewQuestion(chapters)
                    : null,
                onEditQuestion: currentQuestion != null
                    ? () => _editCurrentQuestion(currentQuestion, chapters)
                    : null,
                onDeleteQuestion: currentQuestion != null
                    ? () => _deleteCurrentQuestion(currentQuestion)
                    : null,
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '工具',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: primaryGreen,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 19,
                    color: primaryGreen,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressHeader({
    required bool isDark,
    required Color primaryGreen,
    required Color textSecondary,
    required int safeIndex,
    required int totalCount,
    required String chapter,
    required List<String> chapters,
    required bool hasActiveFilter,
  }) {
    final progress =
        totalCount <= 0 ? 0.0 : ((safeIndex + 1) / totalCount).clamp(0.0, 1.0);
    final trackColor =
        isDark ? AppColors.darkDivider : const Color(0xFFE7E6E0);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${safeIndex + 1}',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: primaryGreen,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    ' / $totalCount',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w400,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => _showQuickChapterSelector(chapters),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          chapter.trim().isEmpty ? '默认章节' : chapter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasActiveFilter)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedChapter = null;
                          _selectedTypeFilter = null;
                          _scopeFilter = StudyScopeFilter.all;
                          _isRandomOrder = false;
                          _currentIndex = 0;
                        });
                        if (_pageController.hasClients) {
                          _pageController.jumpToPage(0);
                        }
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text(
                        '重置筛选',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  backgroundColor: trackColor,
                  valueColor: AlwaysStoppedAnimation<Color>(primaryGreen),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyQuestionsView({
    required bool isDark,
    required Color primaryGreen,
    required bool hasActiveFilter,
    required List<String> chapters,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 52,
              color: primaryGreen.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 14),
            Text(
              hasActiveFilter ? '当前筛选条件下暂无匹配题目' : '该题库还没有题目',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            if (hasActiveFilter)
              FilledButton.tonal(
                onPressed: () {
                  setState(() {
                    _selectedChapter = null;
                    _selectedTypeFilter = null;
                    _scopeFilter = StudyScopeFilter.all;
                    _isRandomOrder = false;
                    _currentIndex = 0;
                  });
                },
                child: const Text('查看全部题目'),
              )
            else if (widget.deckId != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: primaryGreen),
                onPressed: () => _createNewQuestion(chapters),
                icon: const Icon(Icons.add_rounded),
                label: const Text('添加第一道题'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomActionBar({
    required bool isDark,
    required Color primaryGreen,
    required Color textSecondary,
    required Color dividerColor,
    required List<Question> questions,
    required int safeIndex,
    required Question? currentQuestion,
  }) {
    final barBg = isDark ? AppColors.darkBottomBar : AppColors.lightBottomBar;
    final isFav = currentQuestion?.isFavorite == true;
    final deck = _liveDeck;

    return Container(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(color: dividerColor, width: 0.8),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: _BottomBarItem(
              icon: Icons.chevron_left_rounded,
              label: '上一题',
              color: safeIndex > 0
                  ? textSecondary
                  : textSecondary.withValues(alpha: 0.45),
              onTap: questions.isEmpty ? null : () => _goPrevious(questions),
            ),
          ),
          Expanded(
            child: _BottomBarItem(
              icon: isFav ? Icons.star_rounded : Icons.star_border_rounded,
              label: isFav ? '已收藏' : '收藏',
              color: isFav ? AppColors.warningAmber : textSecondary,
              isBold: isFav,
              onTap: currentQuestion == null
                  ? null
                  : () => widget.appState.toggleFavorite(currentQuestion),
            ),
          ),
          Expanded(
            child: _BottomBarItem(
              icon: Icons.format_list_bulleted_rounded,
              label: '答题卡',
              color: textSecondary,
              onTap: questions.isEmpty
                  ? null
                  : () {
                      showAnswerSheetModal(
                        context: context,
                        questions: questions,
                        currentIndex: safeIndex,
                        title: widget.customTitle ?? deck?.title ?? '答题卡',
                        onSelectQuestion: (idx) =>
                            _jumpToIndex(idx, questions),
                        onResetProgress: deck == null
                            ? null
                            : () =>
                                widget.appState.resetDeckProgress(deck.id),
                      );
                    },
            ),
          ),
          Expanded(
            child: _BottomBarItem(
              icon: Icons.chevron_right_rounded,
              label: '下一题',
              color: primaryGreen,
              isBold: true,
              onTap: questions.isEmpty ? null : () => _goNext(questions),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTabItem extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color primaryGreen;
  final Color unselectedColor;
  final VoidCallback onTap;

  const _ModeTabItem({
    required this.label,
    required this.isSelected,
    required this.primaryGreen,
    required this.unselectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 18.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                color: isSelected ? primaryGreen : unselectedColor,
              ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isSelected ? 34 : 0,
              height: 3.5,
              decoration: BoxDecoration(
                color: isSelected ? primaryGreen : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomBarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isBold;
  final VoidCallback? onTap;

  const _BottomBarItem({
    required this.icon,
    required this.label,
    required this.color,
    this.isBold = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
