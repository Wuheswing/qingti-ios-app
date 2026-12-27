import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/deck.dart';
import '../models/question.dart';
import '../services/web_search_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

enum _WebHubMode {
  keywordSearch,
  urlScrape,
}

/// 网搜建库 & URL 网页抓取中心（自适应 iPhone 单栏与 iPad 宽屏双栏工作台）
class WebHubScreen extends StatefulWidget {
  final AppStateController appState;
  final String? initialQuery;

  const WebHubScreen({
    super.key,
    required this.appState,
    this.initialQuery,
  });

  @override
  State<WebHubScreen> createState() => _WebHubScreenState();
}

class _WebHubScreenState extends State<WebHubScreen> {
  final WebSearchService _searchService = WebSearchService();

  late _WebHubMode _mode;
  late final TextEditingController _keywordController;
  late final TextEditingController _urlController;
  late final TextEditingController _articleTitleController;
  late final TextEditingController _articleBodyController;

  // 模式一：关键词检索状态
  List<WebKnowledgeItem> _searchResults = const [];
  final Set<int> _selectedResultIndices = <int>{};
  final Set<int> _expandedResultIndices = <int>{};
  bool _isSearching = false;
  bool _hasSearched = false;
  String? _searchError;

  // 模式二：URL 正文抓取状态
  bool _isFetchingUrl = false;
  String? _fetchedEngineName;
  String? _fetchedNormalizedUrl;
  String? _fetchError;

  // 题卡生成与预览状态
  int _targetQuestionCount = 8;
  final Set<QuestionType> _selectedQuestionTypes = {
    QuestionType.singleChoice,
    QuestionType.trueFalse,
    QuestionType.fillBlank,
    QuestionType.essay,
    QuestionType.thinking,
  };
  bool _isGeneratingCards = false;
  List<Question> _previewQuestions = const [];
  String _currentTopicTitle = '';
  String _currentSourceUrl = '';

  static const List<QuestionType> _selectableQuestionTypes = [
    QuestionType.singleChoice,
    QuestionType.trueFalse,
    QuestionType.fillBlank,
    QuestionType.essay,
    QuestionType.thinking,
  ];

  static const List<String> _hotKeywordTags = [
    '制药过程安全',
    '热失控反应',
    '化工原理传热',
    '药理学青霉素',
    '本质安全设计',
    'HAZOP危险分析',
  ];

  static const List<({String label, String url})> _sampleArticleUrls = [
    (
      label: '维基：化学工程',
      url: 'https://zh.wikipedia.org/wiki/%E5%8C%96%E5%AD%A6%E5%B7%A5%E7%A8%8B',
    ),
    (
      label: '维基：青霉素',
      url: 'https://zh.wikipedia.org/wiki/%E9%9D%92%E9%9C%89%E7%B4%A0',
    ),
  ];

  @override
  void initState() {
    super.initState();
    final initQ = (widget.initialQuery ?? '').trim();
    final looksLikeUrl =
        initQ.startsWith('http://') || initQ.startsWith('https://');

    _mode = looksLikeUrl ? _WebHubMode.urlScrape : _WebHubMode.keywordSearch;
    _keywordController = TextEditingController(
      text: looksLikeUrl ? '' : initQ,
    );
    _urlController = TextEditingController(
      text: looksLikeUrl ? initQ : '',
    );
    _articleTitleController = TextEditingController();
    _articleBodyController = TextEditingController();

    if (initQ.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (looksLikeUrl) {
          _fetchWebArticle();
        } else {
          _runKeywordSearch();
        }
      });
    }
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _urlController.dispose();
    _articleTitleController.dispose();
    _articleBodyController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // 核心业务逻辑：检索、抓取、出题制卡、入库
  // ---------------------------------------------------------------------------

  Future<void> _runKeywordSearch([String? overrideQuery]) async {
    if (overrideQuery != null) {
      _keywordController.text = overrideQuery;
    }
    final query = _keywordController.text.trim();
    if (query.isEmpty) {
      _showToast('请输入考试科目或知识点关键词');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _searchError = null;
    });

    try {
      final results = await _searchService.searchPublicKnowledge(query);
      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _selectedResultIndices
          ..clear()
          ..addAll(List.generate(results.length, (i) => i));
        _expandedResultIndices.clear();
        _isSearching = false;
        _currentTopicTitle = query;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _searchError = '检索请求失败：$e';
      });
    }
  }

  Future<void> _fetchWebArticle([String? overrideUrl]) async {
    if (overrideUrl != null) {
      _urlController.text = overrideUrl;
    }
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      _showToast('请输入要抓取的网页链接（URL）');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isFetchingUrl = true;
      _fetchError = null;
    });

    try {
      final article = await _searchService.fetchWebPageArticle(rawUrl);
      if (!mounted) return;
      setState(() {
        _isFetchingUrl = false;
        _fetchedEngineName = article.engine;
        _fetchedNormalizedUrl = article.url;
        _urlController.text = article.url;
        _articleTitleController.text = article.title;
        _articleBodyController.text = article.content;
        _currentTopicTitle = article.title;
        _currentSourceUrl = article.url;
      });
      _showToast('正文提取成功（${article.engine}）');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isFetchingUrl = false;
        _fetchError = e.toString().replaceFirst('FormatException: ', '').replaceFirst('Exception: ', '');
      });
    }
  }

  ({String topicTitle, String combinedContent, String sourceUrl})?
      _collectSelectedMaterialPayload() {
    if (_mode == _WebHubMode.keywordSearch) {
      if (_searchResults.isEmpty || _selectedResultIndices.isEmpty) {
        _showToast('请先联网检索并至少勾选 1 条公开资料');
        return null;
      }
      final sortedIndices = _selectedResultIndices.toList()..sort();
      final buffer = StringBuffer();
      String firstUrl = '';

      for (final idx in sortedIndices) {
        if (idx < 0 || idx >= _searchResults.length) continue;
        final item = _searchResults[idx];
        if (firstUrl.isEmpty && item.url.isNotEmpty) {
          firstUrl = item.url;
        }
        buffer.writeln('## ${item.title}');
        if (item.url.isNotEmpty) {
          buffer.writeln('来源链接：${item.url}');
        }
        buffer.writeln(item.effectiveContent);
        buffer.writeln();
      }

      final queryTitle = _keywordController.text.trim().isNotEmpty
          ? _keywordController.text.trim()
          : _searchResults[sortedIndices.first].title;

      return (
        topicTitle: queryTitle,
        combinedContent: buffer.toString().trim(),
        sourceUrl: firstUrl,
      );
    } else {
      final body = _articleBodyController.text.trim();
      if (body.isEmpty) {
        _showToast('请先抓取网页正文，或在正文编辑框粘贴学习资料');
        return null;
      }
      final title = _articleTitleController.text.trim().isNotEmpty
          ? _articleTitleController.text.trim()
          : '网页导入资料';
      final url = (_fetchedNormalizedUrl ?? _urlController.text).trim();
      return (
        topicTitle: title,
        combinedContent: body,
        sourceUrl: url,
      );
    }
  }

  Future<void> _generateQuestionCards({required bool useAi}) async {
    if (_isGeneratingCards) return;

    final payload = _collectSelectedMaterialPayload();
    if (payload == null) return;

    if (useAi && !widget.appState.settings.hasAiKey) {
      final fallbackConfirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('尚未配置 AI API Key'),
          content: const Text(
            '当前尚未在「设置」中配置大模型 API Key。\n\n是否立即使用「⚡ 免 Key 本地规则引擎」为您自动切分标题与要点生成背题卡片？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('使用免 Key 规则生成'),
            ),
          ],
        ),
      );
      if (fallbackConfirmed != true) return;
      useAi = false;
    }

    setState(() {
      _isGeneratingCards = true;
    });

    try {
      final cards = await _searchService.convertMaterialsToQuestions(
        topicTitle: payload.topicTitle,
        combinedContent: payload.combinedContent,
        sourceUrl: payload.sourceUrl,
        settings: widget.appState.settings,
        useAi: useAi,
        targetCount: _targetQuestionCount,
        targetTypes: Set<QuestionType>.from(_selectedQuestionTypes),
      );

      if (!mounted) return;
      setState(() {
        _previewQuestions = cards;
        _currentTopicTitle = payload.topicTitle;
        _currentSourceUrl = payload.sourceUrl;
        _isGeneratingCards = false;
      });

      _showToast('成功生成 ${cards.length} 张复习题卡，可在预览区增删编辑后保存入库');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isGeneratingCards = false;
      });
      _showToast('生成题卡失败：$e');
    }
  }

  Future<void> _showSaveAsNewDeckDialog() async {
    if (_previewQuestions.isEmpty) return;

    final defaultTitle = _currentTopicTitle.trim().isNotEmpty
        ? _currentTopicTitle.trim()
        : (_mode == _WebHubMode.keywordSearch ? '网搜专题题库' : '网页导入题库');
    final defaultCategory =
        _mode == _WebHubMode.keywordSearch ? '网搜建库' : '网页导入';
    final defaultSubtitle = _mode == _WebHubMode.keywordSearch
        ? '通过联网检索公开百科与文献自动生成（共 ${_previewQuestions.length} 题）'
        : '由网页正文提取转换生成${_currentSourceUrl.isNotEmpty ? ' · $_currentSourceUrl' : ''}';

    final titleCtrl = TextEditingController(text: defaultTitle);
    final subtitleCtrl = TextEditingController(text: defaultSubtitle);
    var selectedCategory = defaultCategory;

    const categoryPresets = ['网搜建库', '网页导入', '专业课程', '考研复习', '我的题库'];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('保存为新题库'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: '题库名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '题库分类',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: categoryPresets.map((cat) {
                      return ChoiceChip(
                        label: Text(cat, style: const TextStyle(fontSize: 12)),
                        selected: selectedCategory == cat,
                        onSelected: (_) {
                          setDialogState(() => selectedCategory = cat);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: subtitleCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: '题库简介（选填）',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.library_add_check_rounded, size: 17),
              label: Text('创建并入库 (${_previewQuestions.length} 题)'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) return;

    final finalTitle =
        titleCtrl.text.trim().isEmpty ? defaultTitle : titleCtrl.text.trim();
    final now = DateTime.now();
    final deckId = 'web_deck_${now.millisecondsSinceEpoch}';

    final newDeck = StudyDeck(
      id: deckId,
      title: finalTitle,
      subtitle: subtitleCtrl.text.trim(),
      category: selectedCategory,
      lastQuestionIndex: 0,
      preferMemorizeMode: true,
      createdAt: now,
      updatedAt: now,
      questions: _previewQuestions
          .map((q) => q.copyWith(chapter: finalTitle))
          .toList(),
    );

    await widget.appState.addDeck(newDeck);
    if (!mounted) return;
    _showToast('已创建新题库「$finalTitle」（共 ${_previewQuestions.length} 题）！');
  }

  Future<void> _showMergeIntoExistingDeckDialog() async {
    if (_previewQuestions.isEmpty) return;

    final decks = widget.appState.decks;
    if (decks.isEmpty) {
      _showToast('当前暂无现有题库，请先点击「保存为新题库」');
      return;
    }

    var targetDeckId = decks.first.id;
    final chapterCtrl = TextEditingController(
      text: _currentTopicTitle.trim().isNotEmpty
          ? _currentTopicTitle.trim()
          : '网络导入章节',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('并入现有题库'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '选择目标题库：',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  ...decks.map((d) {
                    final isSelected = d.id == targetDeckId;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primaryGreen
                              : AppColors.divider,
                          width: isSelected ? 1.6 : 1,
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        onTap: () => setDialogState(() => targetDeckId = d.id),
                        leading: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: isSelected
                              ? AppColors.primaryGreen
                              : AppColors.textMuted,
                          size: 20,
                        ),
                        title: Text(
                          d.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${d.category} · 已有 ${d.questions.length} 题'),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  TextField(
                    controller: chapterCtrl,
                    decoration: const InputDecoration(
                      labelText: '归入章节名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.merge_rounded, size: 18),
              label: Text('确认并入 (${_previewQuestions.length} 题)'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final chapterName = chapterCtrl.text.trim().isEmpty
        ? '网络导入章节'
        : chapterCtrl.text.trim();
    final prepared = _previewQuestions
        .map((q) => q.copyWith(chapter: chapterName))
        .toList();

    await widget.appState.appendQuestionsToDeck(targetDeckId, prepared);
    if (!mounted) return;
    final targetDeck = widget.appState.getDeckById(targetDeckId);
    _showToast(
      '已将 ${prepared.length} 道题卡并入「${targetDeck?.title ?? '目标题库'}」！',
    );
  }

  Future<void> _showEditOrAddQuestionDialog({int? editIndex}) async {
    final existing =
        (editIndex != null && editIndex >= 0 && editIndex < _previewQuestions.length)
            ? _previewQuestions[editIndex]
            : null;

    var selectedType = existing?.type ?? QuestionType.shortAnswer;
    var trueFalseValue = existing?.trueFalseCorrectValue ?? true;
    var singleChoiceCorrect = existing != null &&
            existing.correctOptionLabels.isNotEmpty
        ? existing.correctOptionLabels.first.trim().toUpperCase()
        : 'A';
    if (!const {'A', 'B', 'C', 'D'}.contains(singleChoiceCorrect)) {
      singleChoiceCorrect = 'A';
    }

    final stemCtrl = TextEditingController(text: existing?.stem ?? '');
    final initialAnswerText = existing == null
        ? ''
        : (existing.type == QuestionType.fillBlank
            ? existing.effectiveBlankAnswers.join('\n')
            : (existing.displayAnswerSummary == '暂无参考答案'
                ? ''
                : existing.displayAnswerSummary));
    final answerCtrl = TextEditingController(text: initialAnswerText);
    final explanationCtrl =
        TextEditingController(text: existing?.explanation ?? '');

    final existingOptsByLabel = <String, String>{
      if (existing != null)
        for (final opt in existing.options)
          opt.label.trim().toUpperCase(): opt.text,
    };
    final optACtrl =
        TextEditingController(text: existingOptsByLabel['A'] ?? '');
    final optBCtrl =
        TextEditingController(text: existingOptsByLabel['B'] ?? '');
    final optCCtrl =
        TextEditingController(text: existingOptsByLabel['C'] ?? '');
    final optDCtrl =
        TextEditingController(text: existingOptsByLabel['D'] ?? '');

    const editableTypes = [
      QuestionType.singleChoice,
      QuestionType.trueFalse,
      QuestionType.fillBlank,
      QuestionType.essay,
      QuestionType.thinking,
      QuestionType.shortAnswer,
      QuestionType.termDefinition,
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDarkDialog = Theme.of(ctx).brightness == Brightness.dark;
          final accent = isDarkDialog
              ? AppColors.darkPrimaryGreen
              : AppColors.primaryGreen;

          String stemLabel;
          switch (selectedType) {
            case QuestionType.fillBlank:
              stemLabel = '题干（使用 ________ 标记填空位置）';
            case QuestionType.trueFalse:
              stemLabel = '判断题陈述题干';
            case QuestionType.essay:
              stemLabel = '解答题题干';
            default:
              stemLabel = '题干';
          }

          return AlertDialog(
            title: Text(existing == null ? '手动新增题卡' : '编辑预览题卡'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: editableTypes.map((t) {
                        return ChoiceChip(
                          label: Text(t.label, style: const TextStyle(fontSize: 12)),
                          selected: selectedType == t,
                          onSelected: (_) {
                            setDialogState(() => selectedType = t);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: stemCtrl,
                      maxLines: 3,
                      minLines: 2,
                      decoration: InputDecoration(
                        labelText: stemLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (selectedType == QuestionType.trueFalse) ...[
                      const Text(
                        '标准判断答案：',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('✓ 正确'),
                            selected: trueFalseValue,
                            selectedColor: accent.withValues(alpha: 0.2),
                            onSelected: (_) {
                              setDialogState(() => trueFalseValue = true);
                            },
                          ),
                          ChoiceChip(
                            label: const Text('✕ 错误'),
                            selected: !trueFalseValue,
                            selectedColor:
                                AppColors.errorCoral.withValues(alpha: 0.18),
                            onSelected: (_) {
                              setDialogState(() => trueFalseValue = false);
                            },
                          ),
                        ],
                      ),
                    ] else if (selectedType == QuestionType.singleChoice) ...[
                      const Text(
                        '选项与正确答案：',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      for (final entry in [
                        ('A', optACtrl),
                        ('B', optBCtrl),
                        ('C', optCCtrl),
                        ('D', optDCtrl),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextField(
                            controller: entry.$2,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: '选项 ${entry.$1}',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('正确项：', style: TextStyle(fontSize: 12.5)),
                          for (final lbl in const ['A', 'B', 'C', 'D'])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(lbl),
                              selected: singleChoiceCorrect == lbl,
                              onSelected: (_) {
                                setDialogState(() => singleChoiceCorrect = lbl);
                              },
                            ),
                        ],
                      ),
                    ] else if (selectedType == QuestionType.fillBlank) ...[
                      TextField(
                        controller: answerCtrl,
                        maxLines: 4,
                        minLines: 2,
                        decoration: const InputDecoration(
                          labelText: '每空标准答案（每行 1 空，同义词可用 | 分隔）',
                          hintText: '第 1 空答案\n第 2 空答案',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ] else if (selectedType == QuestionType.essay) ...[
                      TextField(
                        controller: answerCtrl,
                        maxLines: 6,
                        minLines: 4,
                        decoration: const InputDecoration(
                          labelText: '分步参考解答（推荐“步骤 1：标题\\n详细推导”格式）',
                          hintText: '步骤 1：明确概念与机理\n...\n\n步骤 2：关键推导与结论\n...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: answerCtrl,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          labelText: '参考答案（支持“要点标题：详细说明”自动分点）',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: explanationCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: '解析 / 判断依据 / 助记口诀（选填）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('保存卡片'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;
    var cleanStem = stemCtrl.text.trim();
    if (cleanStem.isEmpty) {
      _showToast('题干不能为空');
      return;
    }

    final cleanExplanation = explanationCtrl.text.trim();
    List<QuestionOption> builtOptions = const [];
    List<String> builtCorrectLabels = const [];
    List<String> builtBlankAnswers = const [];
    List<AnswerPoint> builtPoints = const [];
    String builtAnswerText = '';

    if (selectedType == QuestionType.trueFalse) {
      builtOptions = const [
        QuestionOption(label: 'A', text: '正确'),
        QuestionOption(label: 'B', text: '错误'),
      ];
      builtCorrectLabels = [trueFalseValue ? 'A' : 'B'];
      builtAnswerText = trueFalseValue ? '正确答案：正确' : '正确答案：错误';
    } else if (selectedType == QuestionType.fillBlank) {
      if (!Question.blankPlaceholderPattern.hasMatch(cleanStem)) {
        cleanStem = '$cleanStem（________）';
      }
      builtBlankAnswers = Question.parseBlankAnswersFromText(answerCtrl.text);
      builtAnswerText = builtBlankAnswers.isEmpty
          ? answerCtrl.text.trim()
          : (builtBlankAnswers.length == 1
              ? builtBlankAnswers.first
              : [
                  for (var i = 0; i < builtBlankAnswers.length; i++)
                    '第 ${i + 1} 空：${builtBlankAnswers[i]}',
                ].join('\n'));
    } else if (selectedType == QuestionType.singleChoice) {
      final candidateOpts = [
        QuestionOption(label: 'A', text: optACtrl.text.trim()),
        QuestionOption(label: 'B', text: optBCtrl.text.trim()),
        QuestionOption(label: 'C', text: optCCtrl.text.trim()),
        QuestionOption(label: 'D', text: optDCtrl.text.trim()),
      ].where((o) => o.text.isNotEmpty).toList();
      builtOptions = candidateOpts.isNotEmpty
          ? candidateOpts
          : (existing?.options ?? const []);
      builtCorrectLabels = [singleChoiceCorrect];
      builtAnswerText = '正确答案：$singleChoiceCorrect';
    } else if (selectedType == QuestionType.essay) {
      final cleanAns = answerCtrl.text.trim();
      final parsed = Question.parsePointsFromText(cleanAns);
      builtPoints = parsed.isNotEmpty
          ? parsed
          : (cleanAns.isNotEmpty
              ? [AnswerPoint(title: '步骤 1：参考解答', detail: cleanAns)]
              : const []);
      builtAnswerText = cleanAns;
    } else {
      final cleanAns = answerCtrl.text.trim();
      builtPoints = Question.parsePointsFromText(cleanAns);
      builtAnswerText = cleanAns;
    }

    setState(() {
      if (existing != null && editIndex != null) {
        final updated = existing.copyWith(
          type: selectedType,
          stem: cleanStem,
          options: builtOptions,
          correctOptionLabels: builtCorrectLabels,
          blankAnswers: builtBlankAnswers,
          answerText: builtAnswerText,
          answerPoints: builtPoints,
          explanation: cleanExplanation,
        );
        _previewQuestions = [..._previewQuestions]..[editIndex] = updated;
      } else {
        final added = Question(
          id: 'web_manual_${DateTime.now().microsecondsSinceEpoch}',
          deckId: '',
          chapter: _currentTopicTitle.isEmpty ? '网络资料导入' : _currentTopicTitle,
          orderIndex: _previewQuestions.length,
          type: selectedType,
          stem: cleanStem,
          options: builtOptions,
          correctOptionLabels: builtCorrectLabels,
          blankAnswers: builtBlankAnswers,
          answerText: builtAnswerText,
          answerPoints: builtPoints,
          explanation: cleanExplanation,
          sourceUrl: _currentSourceUrl,
        );
        _previewQuestions = [..._previewQuestions, added];
      }
    });
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return;
    try {
      if (kIsWeb) {
        await launchUrl(uri, webOnlyWindowName: '_blank');
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
        if (!ok) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: rawUrl));
      _showToast('已复制原文链接至剪贴板');
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // 自适应界面构建（iPhone 单栏 / iPad 宽屏双栏工作台）
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkDivider : AppColors.divider;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
    final isWideWorkspace = MediaQuery.sizeOf(context).width >= 880;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              '联网搜资料与网页建库',
              style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700),
            ),
            actions: [
              if (_previewQuestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: FilledButton.tonalIcon(
                    onPressed: _showSaveAsNewDeckDialog,
                    icon: const Icon(Icons.library_add_rounded, size: 17),
                    label: Text('入库 (${_previewQuestions.length})'),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            child: isWideWorkspace
                ? _buildWideTabletTwoColumnLayout(
                    isDark: isDark,
                    primary: primary,
                    surface: surface,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  )
                : _buildMobileSingleColumnLayout(
                    isDark: isDark,
                    primary: primary,
                    surface: surface,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
          ),
        );
      },
    );
  }

  Widget _buildWideTabletTwoColumnLayout({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 左侧工作栏：模式切换 + 资料检索 / URL 抓取 + 一键制卡控制区
        Expanded(
          flex: 5,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 14, 10),
                child: _buildModeSegmentedSwitcher(
                  isDark: isDark,
                  primary: primary,
                  surface: surface,
                  border: border,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 14, 16),
                  children: [
                    if (_mode == _WebHubMode.keywordSearch)
                      _buildKeywordModeSection(
                        isDark: isDark,
                        primary: primary,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      )
                    else
                      _buildUrlScrapeModeSection(
                        isDark: isDark,
                        primary: primary,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 14, 16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkBottomBar : AppColors.lightBottomBar,
                  border: Border(top: BorderSide(color: border)),
                ),
                child: _buildCardGenerationActionBar(
                  isDark: isDark,
                  primary: primary,
                  surface: surface,
                  border: border,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, thickness: 1, color: border),
        // 右侧工作栏：生成题卡预览与入库管理
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 22, 28),
            children: [
              _buildPreviewDeckWorkspace(
                isDark: isDark,
                primary: primary,
                surface: surface,
                border: border,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileSingleColumnLayout({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        _buildModeSegmentedSwitcher(
          isDark: isDark,
          primary: primary,
          surface: surface,
          border: border,
        ),
        const SizedBox(height: 14),
        if (_mode == _WebHubMode.keywordSearch)
          _buildKeywordModeSection(
            isDark: isDark,
            primary: primary,
            surface: surface,
            border: border,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          )
        else
          _buildUrlScrapeModeSection(
            isDark: isDark,
            primary: primary,
            surface: surface,
            border: border,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: _buildCardGenerationActionBar(
            isDark: isDark,
            primary: primary,
            surface: surface,
            border: border,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        _buildPreviewDeckWorkspace(
          isDark: isDark,
          primary: primary,
          surface: surface,
          border: border,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
        ),
      ],
    );
  }

  Widget _buildModeSegmentedSwitcher({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
  }) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<_WebHubMode>(
        segments: const [
          ButtonSegment<_WebHubMode>(
            value: _WebHubMode.keywordSearch,
            icon: Icon(Icons.travel_explore_rounded, size: 18),
            label: Text('关键词搜资料建库'),
          ),
          ButtonSegment<_WebHubMode>(
            value: _WebHubMode.urlScrape,
            icon: Icon(Icons.add_link_rounded, size: 18),
            label: Text('网页链接(URL)抓取'),
          ),
        ],
        selected: {_mode},
        showSelectedIcon: false,
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        onSelectionChanged: (selection) {
          setState(() => _mode = selection.first);
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 模式一：按关键词联网搜资料建库
  // ---------------------------------------------------------------------------

  Widget _buildKeywordModeSection({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _keywordController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _runKeywordSearch(),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _keywordController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () {
                                  setState(() => _keywordController.clear());
                                },
                              )
                            : null,
                        hintText: '输入考试科目、章节或专业考点关键词...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _isSearching ? null : () => _runKeywordSearch(),
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isSearching
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.public_rounded, size: 17),
                    label: const Text('联网检索'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '热门考点快捷检索：',
                style: TextStyle(fontSize: 12, color: textSecondary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _hotKeywordTags.map((tag) {
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    onPressed: _isSearching
                        ? null
                        : () => _runKeywordSearch(tag),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_isSearching)
          _buildInfoCard(
            surface: surface,
            border: border,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: primary,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '正在实时检索公开百科词条与 OpenAlex 学术文献...',
                  style: TextStyle(fontSize: 13, color: textSecondary),
                ),
              ],
            ),
          )
        else if (_searchError != null)
          _buildInfoCard(
            surface: surface,
            border: border,
            child: Column(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.warningAmber,
                  size: 28,
                ),
                const SizedBox(height: 6),
                Text(
                  _searchError!,
                  style: TextStyle(fontSize: 13, color: textSecondary),
                ),
              ],
            ),
          )
        else if (_hasSearched && _searchResults.isEmpty)
          _buildInfoCard(
            surface: surface,
            border: border,
            child: Text(
              '未检索到相关公开资料，请尝试换用更精炼的学科核心词汇（如“热失控”、“传热”、“青霉素”）。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),
          )
        else if (_searchResults.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '检索到 ${_searchResults.length} 条资料（已选 ${_selectedResultIndices.length} 条纳入建库）',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_selectedResultIndices.length ==
                        _searchResults.length) {
                      _selectedResultIndices.clear();
                    } else {
                      _selectedResultIndices
                        ..clear()
                        ..addAll(
                          List.generate(_searchResults.length, (i) => i),
                        );
                    }
                  });
                },
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  _selectedResultIndices.length == _searchResults.length
                      ? '取消全选'
                      : '全选',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...List.generate(_searchResults.length, (index) {
            final item = _searchResults[index];
            final isChecked = _selectedResultIndices.contains(index);
            final isExpanded = _expandedResultIndices.contains(index);
            final isAcademic = item.sourceName.contains('OpenAlex');

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isChecked
                      ? primary.withValues(alpha: 0.55)
                      : border,
                  width: isChecked ? 1.4 : 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: isChecked,
                      activeColor: primary,
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedResultIndices.add(index);
                          } else {
                            _selectedResultIndices.remove(index);
                          }
                        });
                      },
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isAcademic
                                      ? AppColors.warningAmber
                                          .withValues(alpha: 0.14)
                                      : primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.sourceName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isAcademic
                                        ? AppColors.warningAmber
                                        : primary,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (item.url.isNotEmpty)
                                InkWell(
                                  onTap: () => _openExternalUrl(item.url),
                                  child: Icon(
                                    Icons.open_in_new_rounded,
                                    size: 15,
                                    color: textSecondary,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            isExpanded ? item.effectiveContent : item.snippet,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.48,
                              color: isExpanded ? textPrimary : textSecondary,
                            ),
                          ),
                          if (item.effectiveContent.length >
                              item.snippet.length + 10)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    if (isExpanded) {
                                      _expandedResultIndices.remove(index);
                                    } else {
                                      _expandedResultIndices.add(index);
                                    }
                                  });
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                ),
                                icon: Icon(
                                  isExpanded
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  isExpanded ? '收起全文' : '查看全文',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 模式二：输入网页链接（URL）抓取导入
  // ---------------------------------------------------------------------------

  Widget _buildUrlScrapeModeSection({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final charCount = _articleBodyController.text.trim().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _urlController,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _fetchWebArticle(),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.link_rounded, size: 20),
                        suffixIcon: IconButton(
                          tooltip: '粘贴剪贴板链接',
                          icon: const Icon(Icons.content_paste_rounded, size: 18),
                          onPressed: () async {
                            final data = await Clipboard.getData('text/plain');
                            final pasted = data?.text?.trim() ?? '';
                            if (pasted.isNotEmpty) {
                              setState(() => _urlController.text = pasted);
                            }
                          },
                        ),
                        hintText: '输入复习文章或百科网页链接 (https://...)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed:
                        _isFetchingUrl ? null : () => _fetchWebArticle(),
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isFetchingUrl
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_download_outlined, size: 17),
                    label: const Text('抓取网页正文'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '一键试用示例网页：',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                  ..._sampleArticleUrls.map((sample) {
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        sample.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _isFetchingUrl
                          ? null
                          : () => _fetchWebArticle(sample.url),
                    );
                  }),
                ],
              ),
              if (_fetchError != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: AppColors.errorCoral,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _fetchError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.errorCoral,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.article_outlined, size: 18, color: primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '网页正文提取与润色（可手动编辑）',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  if (_fetchedEngineName != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        _fetchedEngineName!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        color: primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _articleTitleController,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: '专题 / 网页标题',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (val) => _currentTopicTitle = val.trim(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _articleBodyController,
                minLines: 7,
                maxLines: 14,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 13, height: 1.5, color: textPrimary),
                decoration: InputDecoration(
                  alignLabelWithHint: true,
                  labelText: '提取出的干净正文（也可直接粘贴网页重点段落）',
                  helperText: charCount > 0
                      ? '当前共 $charCount 字 · 支持保留 # 标题与列表层级用于智能切分题卡'
                      : '点击上方「抓取网页正文」自动净化广告与导航栏',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 一键转题卡操作栏（免 Key 本地规则 / AI 智能出题）
  // ---------------------------------------------------------------------------

  Widget _buildCardGenerationActionBar({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final hasAiKey = widget.appState.settings.hasAiKey;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '目标生成题量：',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            ...[5, 8, 12].map((count) {
              return ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text('$count 题', style: const TextStyle(fontSize: 12)),
                selected: _targetQuestionCount == count,
                onSelected: (_) {
                  setState(() => _targetQuestionCount = count);
                },
              );
            }),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '生成题型（可多选）：',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            ..._selectableQuestionTypes.map((type) {
              final isSelected = _selectedQuestionTypes.contains(type);
              return FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(type.label, style: const TextStyle(fontSize: 12)),
                selected: isSelected,
                selectedColor: primary.withValues(alpha: 0.16),
                checkmarkColor: primary,
                onSelected: (selected) {
                  if (!selected && _selectedQuestionTypes.length <= 1) {
                    _showToast('请至少保留 1 种生成题型');
                    return;
                  }
                  setState(() {
                    if (selected) {
                      _selectedQuestionTypes.add(type);
                    } else {
                      _selectedQuestionTypes.remove(type);
                    }
                  });
                },
              );
            }),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _isGeneratingCards
                  ? null
                  : () => _generateQuestionCards(useAi: false),
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isGeneratingCards
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bolt_rounded, size: 18),
              label: const Text(
                '免 Key 本地规则一键转题卡',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _isGeneratingCards
                  ? null
                  : () => _generateQuestionCards(useAi: true),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                side: BorderSide(color: primary.withValues(alpha: 0.6)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(Icons.auto_awesome_rounded, size: 17, color: primary),
              label: Text(
                hasAiKey ? 'AI 智能出题制卡' : 'AI 智能出题制卡 (需配 Key)',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 题卡预览、增删编辑与保存入库工作区
  // ---------------------------------------------------------------------------

  Widget _buildPreviewDeckWorkspace({
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final mintBg =
        isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
    final mintBorder =
        isDark ? AppColors.darkAnswerBorder : AppColors.answerCardBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.style_outlined, size: 20, color: primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _previewQuestions.isEmpty
                    ? '生成题目卡片预览'
                    : '生成题目卡片预览（共 ${_previewQuestions.length} 题）',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _showEditOrAddQuestionDialog(),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('新增题卡', style: TextStyle(fontSize: 12.5)),
            ),
            if (_previewQuestions.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => _previewQuestions = const []),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppColors.errorCoral,
                ),
                child: const Text('清空', style: TextStyle(fontSize: 12.5)),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_previewQuestions.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: mintBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: mintBorder),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _showSaveAsNewDeckDialog,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                  ),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                  label: const Text('保存为新题库'),
                ),
                OutlinedButton.icon(
                  onPressed: _showMergeIntoExistingDeckDialog,
                  icon: Icon(Icons.merge_rounded, size: 18, color: primary),
                  label: Text(
                    '并入现有题库',
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...List.generate(_previewQuestions.length, (index) {
            final q = _previewQuestions[index];
            final points = q.effectiveAnswerPoints;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          q.type.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.black : Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '第 ${index + 1} 题',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '编辑本题',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _showEditOrAddQuestionDialog(editIndex: index),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: textSecondary,
                        ),
                      ),
                      IconButton(
                        tooltip: '删除本题',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _previewQuestions = [..._previewQuestions]
                              ..removeAt(index);
                          });
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: AppColors.errorCoral,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    q.stem,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (q.type == QuestionType.trueFalse) ...[
                    _buildTrueFalsePreviewBlock(
                      question: q,
                      isDark: isDark,
                      primary: primary,
                      surface: surface,
                      border: border,
                      mintBg: mintBg,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ] else if (q.type == QuestionType.fillBlank) ...[
                    _buildFillBlankPreviewBlock(
                      question: q,
                      primary: primary,
                      mintBg: mintBg,
                      mintBorder: mintBorder,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ] else if (q.type == QuestionType.essay) ...[
                    _buildEssayPreviewBlock(
                      question: q,
                      points: points,
                      primary: primary,
                      mintBg: mintBg,
                      mintBorder: mintBorder,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ] else if (q.options.isNotEmpty) ...[
                    ...q.options.map((opt) {
                      final isRight = q.correctOptionLabels
                          .map((e) => e.toUpperCase())
                          .contains(opt.label.toUpperCase());
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isRight
                              ? mintBg
                              : surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isRight ? primary : border,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${opt.label}. ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isRight ? primary : textSecondary,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                opt.text,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            if (isRight)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                                color: primary,
                              ),
                          ],
                        ),
                      );
                    }),
                  ] else if (points.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: mintBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: mintBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '参考答案要点',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...List.generate(points.length, (pIdx) {
                            final pt = points[pIdx];
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: pIdx == points.length - 1 ? 0 : 8,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pt.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    pt.detail,
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.48,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: mintBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: mintBorder),
                      ),
                      child: Text(
                        q.displayAnswerSummary,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.5,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                  if (q.sourceUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _openExternalUrl(q.sourceUrl),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 14,
                            color: textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              q.sourceUrl,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ] else
          _buildInfoCard(
            surface: surface,
            border: border,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Icon(
                    Icons.auto_stories_outlined,
                    size: 40,
                    color: primary.withValues(alpha: 0.65),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '暂无预览题卡',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '1. 先按关键词联网检索公开资料（或输入 URL 抓取网页正文）\n'
                    '2. 点击「⚡ 免 Key 本地规则一键转题卡」或「✨ AI 智能出题制卡」\n'
                    '3. 在此处预览分点背题卡，一键保存为新题库或并入现有题库！',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.6,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFillBlankPreviewBlock({
    required Question question,
    required Color primary,
    required Color mintBg,
    required Color mintBorder,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final blanks = question.effectiveBlankAnswers;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mintBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: mintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '填空标准答案',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: primary,
            ),
          ),
          const SizedBox(height: 8),
          if (blanks.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (var i = 0; i < blanks.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '第 ${i + 1} 空：${blanks[i]}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ),
              ],
            )
          else
            Text(
              question.displayAnswerSummary,
              style: TextStyle(fontSize: 13, color: textPrimary),
            ),
          if (question.explanation.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              question.explanation.trim(),
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrueFalsePreviewBlock({
    required Question question,
    required bool isDark,
    required Color primary,
    required Color surface,
    required Color border,
    required Color mintBg,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final tfValue = question.trueFalseCorrectValue;
    final isTrueRight = tfValue == true;
    final isFalseRight = tfValue == false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isTrueRight ? mintBg : surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isTrueRight ? primary : border,
                  width: isTrueRight ? 1.5 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '✓ 正确',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isTrueRight ? FontWeight.w700 : FontWeight.w500,
                      color: isTrueRight ? primary : textSecondary,
                    ),
                  ),
                  if (isTrueRight) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.check_circle_rounded, size: 15, color: primary),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isFalseRight
                    ? (isDark
                        ? AppColors.errorCoral.withValues(alpha: 0.2)
                        : AppColors.errorSoft)
                    : surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isFalseRight ? AppColors.errorCoral : border,
                  width: isFalseRight ? 1.5 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '✕ 错误',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isFalseRight ? FontWeight.w700 : FontWeight.w500,
                      color: isFalseRight ? AppColors.errorCoral : textSecondary,
                    ),
                  ),
                  if (isFalseRight) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: AppColors.errorCoral,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (question.explanation.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: mintBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              question.explanation.trim(),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: textPrimary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEssayPreviewBlock({
    required Question question,
    required List<AnswerPoint> points,
    required Color primary,
    required Color mintBg,
    required Color mintBorder,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mintBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: mintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.format_list_numbered_rounded, size: 15, color: primary),
              const SizedBox(width: 5),
              Text(
                '参考解答（分步）',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (points.isNotEmpty)
            ...List.generate(points.length, (pIdx) {
              final pt = points[pIdx];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: pIdx == points.length - 1 ? 0 : 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pt.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pt.detail,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.48,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            })
          else
            Text(
              question.displayAnswerSummary,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: textPrimary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required Color surface,
    required Color border,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: child,
    );
  }
}
