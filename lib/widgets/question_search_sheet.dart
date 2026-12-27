import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_settings.dart';
import '../models/question.dart';
import '../services/web_search_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// 题目内一键联网搜题与延伸解析面板
/// - `isEmbeddedPane == false`：手机/平板底部弹窗抽屉（带拖拽把手与关闭按钮）
/// - `isEmbeddedPane == true`：iPad 横屏右侧常驻分栏（切题自动刷新检索词并支持一键/自动检索）
class QuestionSearchPanel extends StatefulWidget {
  final Question question;
  final AppStateController appState;
  final bool isEmbeddedPane;

  const QuestionSearchPanel({
    super.key,
    required this.question,
    required this.appState,
    this.isEmbeddedPane = false,
  });

  @override
  State<QuestionSearchPanel> createState() => _QuestionSearchPanelState();
}

class _QuestionSearchPanelState extends State<QuestionSearchPanel> {
  final WebSearchService _searchService = WebSearchService();
  late final TextEditingController _searchController;

  List<WebKnowledgeItem> _results = const [];
  bool _isSearching = false;
  bool _hasSearched = false;
  String? _searchError;

  String? _aiInsight;
  bool _isGeneratingAi = false;
  bool _aiAdopted = false;

  bool _autoSearchOnSwitch = false;
  int _activeSearchToken = 0;

  final Set<String> _expandedCardKeys = <String>{};
  final Set<String> _adoptedCardKeys = <String>{};

  static const List<({String label, IconData icon, SearchEnginePreset preset})>
      _engineButtons = [
    (
      label: '百度搜索',
      icon: Icons.travel_explore_rounded,
      preset: SearchEnginePreset.baidu,
    ),
    (
      label: 'Bing',
      icon: Icons.public_rounded,
      preset: SearchEnginePreset.bing,
    ),
    (
      label: '百度百科',
      icon: Icons.menu_book_rounded,
      preset: SearchEnginePreset.baike,
    ),
    (
      label: '知乎',
      icon: Icons.forum_outlined,
      preset: SearchEnginePreset.zhihu,
    ),
    (
      label: '百度学术',
      icon: Icons.school_outlined,
      preset: SearchEnginePreset.scholar,
    ),
  ];

  @override
  void initState() {
    super.initState();
    final initialKeywords =
        WebSearchService.extractSearchKeywords(widget.question.stem);
    _searchController = TextEditingController(text: initialKeywords);

    // 底部弹窗打开代表用户主动点击了本题“搜题”，立即发起实时检索
    if (!widget.isEmbeddedPane && initialKeywords.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _performSearch();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant QuestionSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question.id != widget.question.id) {
      _activeSearchToken++;
      final freshKeywords =
          WebSearchService.extractSearchKeywords(widget.question.stem);
      _searchController.text = freshKeywords;

      setState(() {
        _results = const [];
        _isSearching = false;
        _hasSearched = false;
        _searchError = null;
        _aiInsight = null;
        _isGeneratingAi = false;
        _aiAdopted = false;
        _expandedCardKeys.clear();
        _adoptedCardKeys.clear();
      });

      if (widget.isEmbeddedPane &&
          _autoSearchOnSwitch &&
          freshKeywords.isNotEmpty) {
        _performSearch();
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 从 AppStateController 获取本题最新快照，确保连续多次“采纳到笔记”不会互相覆盖
  Question _resolveLatestQuestion() {
    final deck = widget.appState.getDeckById(widget.question.deckId);
    if (deck != null) {
      for (final q in deck.questions) {
        if (q.id == widget.question.id) {
          return q;
        }
      }
    }
    return widget.question;
  }

  String get _effectiveQuery {
    final input = _searchController.text.trim();
    if (input.isNotEmpty) return input;
    final extracted =
        WebSearchService.extractSearchKeywords(widget.question.stem);
    return extracted.isNotEmpty ? extracted : widget.question.stem.trim();
  }

  Future<void> _performSearch() async {
    final q = _effectiveQuery;
    if (q.isEmpty) return;

    FocusScope.of(context).unfocus();
    final token = ++_activeSearchToken;

    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _searchError = null;
    });

    try {
      final items = await _searchService.searchPublicKnowledge(q);
      if (!mounted || token != _activeSearchToken) return;
      setState(() {
        _results = items;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted || token != _activeSearchToken) return;
      setState(() {
        _isSearching = false;
        _searchError = '联网检索超时或网络受限，您也可点击上方搜索引擎直达按钮查阅。';
      });
    }
  }

  Future<void> _generateAiInsight() async {
    if (_isGeneratingAi) return;
    final token = _activeSearchToken;

    setState(() {
      _isGeneratingAi = true;
      _aiAdopted = false;
    });

    try {
      final latestQ = _resolveLatestQuestion();
      final insight = await _searchService.generateAiQuestionInsight(
        latestQ,
        _results,
        widget.appState.settings,
      );
      if (!mounted || token != _activeSearchToken) return;
      setState(() {
        _aiInsight = insight;
        _isGeneratingAi = false;
      });
    } catch (e) {
      if (!mounted || token != _activeSearchToken) return;
      setState(() {
        _isGeneratingAi = false;
      });
      _showToast('生成讲解失败：$e');
    }
  }

  Future<void> _adoptToQuestionNote({
    required String header,
    required String body,
    String? cardKey,
    bool isAiCard = false,
  }) async {
    final cleanBody = body.trim();
    if (cleanBody.isEmpty) return;

    final current = _resolveLatestQuestion();
    final existing = current.userNote.trim();
    final block = '【$header】\n$cleanBody';

    final newNote = existing.isEmpty ? block : '$existing\n\n$block';
    await widget.appState.updateQuestion(current.copyWith(userNote: newNote));

    if (!mounted) return;
    setState(() {
      if (cardKey != null) {
        _adoptedCardKeys.add(cardKey);
      }
      if (isAiCard) {
        _aiAdopted = true;
      }
    });
    _showToast('已采纳并追加到本题个人笔记');
  }

  Future<void> _openUrlSmart(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) {
      _showToast('无效的链接地址');
      return;
    }

    try {
      bool launched = false;
      if (kIsWeb) {
        launched = await launchUrl(uri, webOnlyWindowName: '_blank');
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iPhone / iPad 优先使用内嵌 Safari 视图控制器打开，无需跳出轻题 App
        try {
          launched = await launchUrl(
            uri,
            mode: LaunchMode.inAppBrowserView,
          );
        } catch (_) {
          launched = false;
        }
        if (!launched) {
          launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } else {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }

      if (!launched && mounted) {
        await Clipboard.setData(ClipboardData(text: rawUrl));
        _showToast('无法直接唤起浏览器，已为您复制链接');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: rawUrl));
      if (mounted) {
        _showToast('已复制链接至剪贴板');
      }
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary =
        isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
    final bgColor =
        isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final surfaceColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkDivider : AppColors.divider;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final settings = widget.appState.settings;
        return Container(
          color: bgColor,
          child: Column(
            children: [
              if (!widget.isEmbeddedPane) _buildModalDragHandle(borderColor),
              _buildHeaderBar(
                isDark: isDark,
                primary: primary,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                borderColor: borderColor,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    _buildSearchInputCard(
                      isDark: isDark,
                      primary: primary,
                      surfaceColor: surfaceColor,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                    const SizedBox(height: 12),
                    _buildSearchEngineBar(
                      isDark: isDark,
                      primary: primary,
                      surfaceColor: surfaceColor,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      defaultEngine: settings.defaultSearchEngine,
                    ),
                    const SizedBox(height: 14),
                    _buildAiInsightCard(
                      isDark: isDark,
                      primary: primary,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      settings: settings,
                    ),
                    const SizedBox(height: 16),
                    _buildKnowledgeSectionHeader(
                      primary: primary,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                    const SizedBox(height: 10),
                    _buildKnowledgeResultsArea(
                      isDark: isDark,
                      primary: primary,
                      surfaceColor: surfaceColor,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModalDragHandle(Color borderColor) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Center(
        child: Container(
          width: 38,
          height: 4,
          decoration: BoxDecoration(
            color: borderColor,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBar({
    required bool isDark,
    required Color primary,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderColor,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        widget.isEmbeddedPane ? 12 : 6,
        12,
        10,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.manage_search_rounded,
              size: 20,
              color: primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.isEmbeddedPane ? '当前题目检索' : '联网搜题与延伸解析',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.question.type.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  widget.question.stem,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),
          if (widget.isEmbeddedPane)
            Tooltip(
              message: '切换题目时自动触发百科与学术检索',
              child: FilterChip(
                label: const Text('切题自动搜', style: TextStyle(fontSize: 11.5)),
                selected: _autoSearchOnSwitch,
                visualDensity: VisualDensity.compact,
                onSelected: (val) {
                  setState(() => _autoSearchOnSwitch = val);
                  if (val && !_hasSearched && !_isSearching) {
                    _performSearch();
                  }
                },
              ),
            )
          else
            IconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icon(Icons.close_rounded, color: textSecondary),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchInputCard({
    required bool isDark,
    required Color primary,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 20, color: textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _performSearch(),
              style: TextStyle(fontSize: 14, color: textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '输入或修改核心考点关键词...',
                hintStyle: TextStyle(color: textSecondary, fontSize: 13.5),
              ),
            ),
          ),
          IconButton(
            tooltip: '重置为本题核心词',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              final extracted = WebSearchService.extractSearchKeywords(
                widget.question.stem,
              );
              _searchController.text = extracted;
            },
            icon: Icon(
              Icons.restart_alt_rounded,
              size: 18,
              color: textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: _isSearching ? null : _performSearch,
            style: FilledButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: isDark ? Colors.black : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: const Size(64, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isSearching
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    '检索',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchEngineBar({
    required bool isDark,
    required Color primary,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required SearchEnginePreset defaultEngine,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '外部搜索引擎一键直达（内嵌浏览）',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _engineButtons.map((btn) {
              final isDefault = btn.preset == defaultEngine;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  avatar: Icon(
                    btn.icon,
                    size: 15,
                    color: isDefault ? primary : textSecondary,
                  ),
                  label: Text(
                    btn.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isDefault ? FontWeight.w700 : FontWeight.w500,
                      color: isDefault ? primary : textPrimary,
                    ),
                  ),
                  backgroundColor: isDefault
                      ? primary.withValues(alpha: 0.1)
                      : surfaceColor,
                  side: BorderSide(
                    color: isDefault
                        ? primary.withValues(alpha: 0.45)
                        : borderColor,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  onPressed: () {
                    final url = btn.preset.buildSearchUrl(_effectiveQuery);
                    _openUrlSmart(url);
                  },
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildAiInsightCard({
    required bool isDark,
    required Color primary,
    required Color textPrimary,
    required Color textSecondary,
    required AppSettings settings,
  }) {
    final mintBg =
        isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint;
    final mintBorder =
        isDark ? AppColors.darkAnswerBorder : AppColors.answerCardBorder;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: mintBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: mintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '✨ AI 深度讲解与助记口诀',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  settings.hasAiKey ? settings.aiPreset.label : '智能速览 (免 Key)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_aiInsight == null && !_isGeneratingAi)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '结合本题结构与当前联网检索资料，一键提炼考点剖析、秒记口诀与易混辨析。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonalIcon(
                  onPressed: _generateAiInsight,
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('生成讲解', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            )
          else if (_isGeneratingAi)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '正在融合题目与检索摘要生成深度讲解...',
                    style: TextStyle(fontSize: 13, color: textSecondary),
                  ),
                ],
              ),
            )
          else if (_aiInsight != null) ...[
            const SizedBox(height: 4),
            SelectableText(
              _aiInsight!,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.55,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: () => _adoptToQuestionNote(
                    header: settings.hasAiKey ? 'AI 深度讲解与口诀' : '考点速览与助记口诀',
                    body: _aiInsight!,
                    isAiCard: true,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: Icon(
                    _aiAdopted
                        ? Icons.check_circle_rounded
                        : Icons.push_pin_rounded,
                    size: 15,
                  ),
                  label: Text(
                    _aiAdopted ? '已写入本题笔记' : '📌 采纳到本题笔记',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _generateAiInsight,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('重新生成', style: TextStyle(fontSize: 12)),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _aiInsight!));
                    _showToast('讲解内容已复制');
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text('复制', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKnowledgeSectionHeader({
    required Color primary,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Row(
      children: [
        Icon(Icons.library_books_outlined, size: 17, color: primary),
        const SizedBox(width: 6),
        Text(
          '百科与学术文献实时检索',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        const Spacer(),
        if (_hasSearched && !_isSearching)
          Text(
            '共 ${_results.length} 条权威资料',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
      ],
    );
  }

  Widget _buildKnowledgeResultsArea({
    required bool isDark,
    required Color primary,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    if (_isSearching) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '正在并发检索维基百科与 OpenAlex 学术文献库...',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),
          ],
        ),
      );
    }

    if (!_hasSearched) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            Icon(
              Icons.travel_explore_rounded,
              size: 34,
              color: primary.withValues(alpha: 0.75),
            ),
            const SizedBox(height: 10),
            Text(
              '已为您自动提取本题核心检索词',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '「$_effectiveQuery」',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _performSearch,
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
              ),
              icon: const Icon(Icons.search_rounded, size: 17),
              label: const Text('一键检索本题百科与学术资料'),
            ),
          ],
        ),
      );
    }

    if (_searchError != null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 30,
              color: AppColors.warningAmber,
            ),
            const SizedBox(height: 8),
            Text(
              _searchError!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _performSearch,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('重试检索'),
            ),
          ],
        ),
      );
    }

    if (_results.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            Icon(Icons.search_off_rounded, size: 32, color: textSecondary),
            const SizedBox(height: 8),
            Text(
              '未找到直接匹配的公开百科或文献条目',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '建议精简上方搜索框中的关键词（保留 1~2 个核心名词），或直接点击上方「百度搜索 / 知乎 / 百度学术」查阅。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.45, color: textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      children: List.generate(_results.length, (index) {
        final item = _results[index];
        final cardKey = '${item.url}_$index';
        final isExpanded = _expandedCardKeys.contains(cardKey);
        final isAdopted = _adoptedCardKeys.contains(cardKey);
        final canExpand =
            item.fullContent.length > item.snippet.length + 12;
        final isAcademic = item.sourceName.contains('OpenAlex');

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: borderColor),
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
                      color: isAcademic
                          ? AppColors.warningAmber.withValues(alpha: 0.14)
                          : primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAcademic
                              ? Icons.science_outlined
                              : Icons.public_rounded,
                          size: 13,
                          color: isAcademic ? AppColors.warningAmber : primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.sourceName,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color:
                                isAcademic ? AppColors.warningAmber : primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (item.url.isNotEmpty)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _openUrlSmart(item.url),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '打开原文链接',
                              style: TextStyle(
                                fontSize: 12,
                                color: primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 13,
                              color: primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SelectableText(
                item.title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                isExpanded ? item.effectiveContent : item.snippet,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.52,
                  color: isExpanded ? textPrimary : textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (canExpand)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          if (isExpanded) {
                            _expandedCardKeys.remove(cardKey);
                          } else {
                            _expandedCardKeys.add(cardKey);
                          }
                        });
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: Icon(
                        isExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 17,
                      ),
                      label: Text(
                        isExpanded ? '收起全文' : '展开全文',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: () => _adoptToQuestionNote(
                      header: '${item.sourceName} · ${item.title}',
                      body: isExpanded ? item.effectiveContent : item.snippet,
                      cardKey: cardKey,
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: Icon(
                      isAdopted
                          ? Icons.check_circle_rounded
                          : Icons.push_pin_outlined,
                      size: 15,
                      color: primary,
                    ),
                    label: Text(
                      isAdopted ? '已采纳至笔记' : '📌 采纳到本题笔记',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }
}

Future<void> showQuestionSearchSheet({
  required BuildContext context,
  required Question question,
  required AppStateController appState,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: Material(
            color: Theme.of(ctx).scaffoldBackgroundColor,
            child: QuestionSearchPanel(
              question: question,
              appState: appState,
            ),
          ),
        ),
      ),
    ),
  );
}
