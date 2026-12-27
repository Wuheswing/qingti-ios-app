import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import '../models/deck.dart';
import '../models/question.dart';
import '../services/ai_generator_service.dart';
import '../services/import_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

enum _ImportTabMode {
  questionBank('导入题库', Icons.file_present_rounded),
  lectureToCards('讲义出题', Icons.auto_awesome_rounded),
  exportBackup('导出备份', Icons.ios_share_rounded);

  final String label;
  final IconData icon;
  const _ImportTabMode(this.label, this.icon);
}

enum _ExportFormat {
  markdown('Markdown 易读备份 (.md)'),
  json('JSON 完整备份 (.json)');

  final String label;
  const _ExportFormat(this.label);
}

class ImportScreen extends StatefulWidget {
  final AppStateController appState;
  final String? initialDeckId;

  const ImportScreen({
    super.key,
    required this.appState,
    this.initialDeckId,
  });

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _ImportTabMode _activeMode = _ImportTabMode.questionBank;

  // --- Mode 1: Direct Question Bank Import ---
  final TextEditingController _bankInputController = TextEditingController();
  final TextEditingController _bankNewTitleController = TextEditingController(
    text: '新导入题库',
  );
  final TextEditingController _bankNewCategoryController =
      TextEditingController(text: '专业课程');
  ImportFormat _selectedImportFormat = ImportFormat.auto;
  String? _pickedBankFileName;
  ImportFormat _detectedFormat = ImportFormat.txtOrMarkdown;
  List<String> _parseWarnings = const [];
  List<Question> _bankPreviewQuestions = [];
  final Set<String> _expandedBankQuestionIds = {};
  bool _bankSaveToExisting = false;
  String? _bankTargetDeckId;
  bool _isPickingBankFile = false;
  Timer? _autoParseDebounce;

  // --- Mode 2: Lecture / PDF Smart Question Generation ---
  final TextEditingController _lectureInputController = TextEditingController();
  final TextEditingController _genNewTitleController = TextEditingController(
    text: '讲义提炼题库',
  );
  final TextEditingController _genNewCategoryController = TextEditingController(
    text: '课堂笔记',
  );
  ExtractedDocumentResult? _extractedDocMeta;
  int _targetQuestionCount = 10;
  QuestionPreference _questionPreference = QuestionPreference.mixed;
  final Set<QuestionType> _selectedQuestionTypes = {
    QuestionType.singleChoice,
    QuestionType.multipleChoice,
    QuestionType.trueFalse,
    QuestionType.fillBlank,
    QuestionType.essay,
    QuestionType.thinking,
  };
  List<Question> _generatedQuestions = [];
  final Set<String> _expandedGenQuestionIds = {};
  bool _genSaveToExisting = false;
  String? _genTargetDeckId;
  bool _isPickingLectureFile = false;
  bool _isGeneratingAi = false;

  // --- Mode 3: Deck Export & Backup ---
  String? _exportDeckId;
  _ExportFormat _exportFormat = _ExportFormat.markdown;

  @override
  void initState() {
    super.initState();
    final initialId = widget.initialDeckId;
    if (initialId != null &&
        widget.appState.decks.any((d) => d.id == initialId)) {
      _bankSaveToExisting = true;
      _bankTargetDeckId = initialId;
      _genSaveToExisting = true;
      _genTargetDeckId = initialId;
      _exportDeckId = initialId;
    } else if (widget.appState.decks.isNotEmpty) {
      final firstId = widget.appState.decks.first.id;
      _bankTargetDeckId = firstId;
      _genTargetDeckId = firstId;
      _exportDeckId = firstId;
    }
  }

  @override
  void dispose() {
    _autoParseDebounce?.cancel();
    _bankInputController.dispose();
    _bankNewTitleController.dispose();
    _bankNewCategoryController.dispose();
    _lectureInputController.dispose();
    _genNewTitleController.dispose();
    _genNewCategoryController.dispose();
    super.dispose();
  }

  void _syncSelectedDeckIds() {
    final decks = widget.appState.decks;
    if (decks.isEmpty) {
      _bankSaveToExisting = false;
      _genSaveToExisting = false;
      _bankTargetDeckId = null;
      _genTargetDeckId = null;
      _exportDeckId = null;
      return;
    }
    final validIds = decks.map((d) => d.id).toSet();
    if (_bankTargetDeckId == null || !validIds.contains(_bankTargetDeckId)) {
      _bankTargetDeckId = decks.first.id;
    }
    if (_genTargetDeckId == null || !validIds.contains(_genTargetDeckId)) {
      _genTargetDeckId = decks.first.id;
    }
    if (_exportDeckId == null || !validIds.contains(_exportDeckId)) {
      _exportDeckId = decks.first.id;
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? AppColors.errorCoral
            : AppColors.primaryGreen,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Mode 1 Actions: Pick File / Fill Template / Parse / Save
  // ---------------------------------------------------------------------------

  Future<void> _pickQuestionBankFile() async {
    if (_isPickingBankFile) return;
    setState(() => _isPickingBankFile = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择题库文件（JSON / Word / TXT / MD / CSV / PDF）',
        type: kIsWeb ? FileType.custom : FileType.any,
        allowedExtensions: kIsWeb
            ? const [
                'json',
                'jsonl',
                'docx',
                'doc',
                'rtf',
                'txt',
                'md',
                'markdown',
                'csv',
                'tsv',
                'pdf',
              ]
            : null,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final extracted = ImportService.extractDocumentFromBytes(
        bytes,
        fileName: picked.name,
      );
      setState(() {
        _pickedBankFileName = picked.name;
        _bankInputController.text = extracted.text;
        _selectedImportFormat = ImportFormat.auto;
      });
      _runBankParsePreview(
        fileNameHint: picked.name,
        extraWarnings: extracted.warnings,
      );
    } catch (e) {
      _showSnack('读取文件失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isPickingBankFile = false);
      }
    }
  }

  Future<void> _pasteClipboardAndParse() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = (data?.text ?? '').trim();
    if (text.isEmpty) {
      _showSnack('剪贴板中暂无可粘贴文本', isError: true);
      return;
    }
    setState(() {
      _pickedBankFileName = null;
      _selectedImportFormat = ImportFormat.auto;
      _bankInputController.text = text;
    });
    _runBankParsePreview();
  }

  void _onBankTextChanged(String value) {
    _autoParseDebounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _bankPreviewQuestions.clear();
        _parseWarnings = const [];
      });
      return;
    }
    setState(() {});
    _autoParseDebounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      _runBankParsePreview(silentSnack: true);
    });
  }

  void _fillSampleTemplate(ImportFormat templateType) {
    String sample;
    switch (templateType) {
      case ImportFormat.csv:
        sample = ImportService.sampleCsvTemplate;
      case ImportFormat.json:
        sample = ImportService.sampleJsonTemplate;
      case ImportFormat.txtOrMarkdown:
      case ImportFormat.auto:
        sample = ImportService.sampleMarkdownTemplate;
    }
    setState(() {
      _pickedBankFileName = null;
      _selectedImportFormat = templateType == ImportFormat.auto
          ? ImportFormat.auto
          : templateType;
      _bankInputController.text = sample;
    });
    _runBankParsePreview();
  }

  void _runBankParsePreview({
    String? fileNameHint,
    bool silentSnack = false,
    List<String> extraWarnings = const [],
  }) {
    _autoParseDebounce?.cancel();
    final raw = _bankInputController.text.trim();
    if (raw.isEmpty) {
      if (!silentSnack) {
        _showSnack('请先选择本地题库文件或粘贴题目文本', isError: true);
      }
      return;
    }
    final result = ImportService.parseQuestions(
      raw,
      format: _selectedImportFormat,
      fileName: fileNameHint ?? _pickedBankFileName,
      defaultDeckId: 'preview_bank',
    );

    setState(() {
      _detectedFormat = result.detectedFormat;
      _parseWarnings = [...extraWarnings, ...result.warnings];
      _bankPreviewQuestions = List<Question>.from(result.questions);
      _expandedBankQuestionIds
        ..clear()
        ..addAll(result.questions.take(3).map((q) => q.id));

      if (result.suggestedTitle != null &&
          result.suggestedTitle!.trim().isNotEmpty) {
        _bankNewTitleController.text = result.suggestedTitle!.trim();
      }
      if (result.suggestedCategory != null &&
          result.suggestedCategory!.trim().isNotEmpty) {
        _bankNewCategoryController.text = result.suggestedCategory!.trim();
      }
    });

    if (silentSnack) return;

    if (result.questions.isEmpty) {
      _showSnack(
        result.warnings.isNotEmpty
            ? result.warnings.first
            : '未能识别出有效题目，请检查格式或参照示例模板',
        isError: true,
      );
    } else {
      _showSnack(
        '成功识别 ${result.questions.length} 道题目（共 ${result.chapters.length} 个章节）',
      );
    }
  }

  Future<void> _saveImportedQuestions({
    required List<Question> questions,
    required bool saveToExisting,
    required String? targetDeckId,
    required String newTitle,
    required String newCategory,
    required VoidCallback onSavedClear,
  }) async {
    if (questions.isEmpty) {
      _showSnack('当前没有可入库的题目，请先解析或生成预览', isError: true);
      return;
    }

    if (saveToExisting) {
      if (targetDeckId == null) {
        _showSnack('请选择要追加的目标题库', isError: true);
        return;
      }
      final deck = widget.appState.getDeckById(targetDeckId);
      await widget.appState.appendQuestionsToDeck(targetDeckId, questions);
      onSavedClear();
      _showSnack(
        '已成功将 ${questions.length} 道题目并入《${deck?.title ?? '现有题库'}》！',
      );
      return;
    }

    final cleanTitle = newTitle.trim().isEmpty ? '未命名题库' : newTitle.trim();
    final cleanCategory =
        newCategory.trim().isEmpty ? '我的题库' : newCategory.trim();
    final now = DateTime.now();
    final deckId = 'deck_${now.microsecondsSinceEpoch}';
    final chapters = questions
        .map((q) => q.chapter.trim())
        .where((c) => c.isNotEmpty)
        .toSet();

    final newDeck = StudyDeck(
      id: deckId,
      title: cleanTitle,
      subtitle: '共 ${chapters.isEmpty ? 1 : chapters.length} 章 · ${questions.length} 题',
      category: cleanCategory,
      lastQuestionIndex: 0,
      preferMemorizeMode: true,
      createdAt: now,
      updatedAt: now,
      questions: questions,
    );

    await widget.appState.addDeck(newDeck);
    setState(() {
      _exportDeckId = deckId;
      _bankTargetDeckId ??= deckId;
      _genTargetDeckId ??= deckId;
    });
    onSavedClear();
    _showSnack('已创建新题库《$cleanTitle》（共 ${questions.length} 题）！');
  }

  // ---------------------------------------------------------------------------
  // Mode 2 Actions: Upload PDF / Lecture -> AI or Offline Key-Free Generation
  // ---------------------------------------------------------------------------

  Future<void> _pickLectureFile() async {
    if (_isPickingLectureFile) return;
    setState(() => _isPickingLectureFile = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择复习讲义或笔记（Word / PDF / MD / TXT）',
        type: kIsWeb ? FileType.custom : FileType.any,
        allowedExtensions: kIsWeb
            ? const ['pdf', 'docx', 'doc', 'rtf', 'md', 'markdown', 'txt']
            : null,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final extracted = ImportService.extractDocumentFromBytes(
        bytes,
        fileName: picked.name,
      );

      final baseTitle = picked.name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      setState(() {
        _extractedDocMeta = extracted;
        _lectureInputController.text = extracted.text;
        if (baseTitle.isNotEmpty) {
          _genNewTitleController.text = baseTitle;
        }
      });

      if (extracted.text.trim().isEmpty) {
        _showSnack(
          '该文档未提取到可编辑文字（若为纯扫描图片版 PDF，建议复制文字粘贴）',
          isError: true,
        );
      } else {
        final pageInfo = extracted.pageCount != null
            ? '${extracted.pageCount} 页 · '
            : '';
        _showSnack('已提取 ${picked.name}（$pageInfo${extracted.charCount} 字）');
      }
    } catch (e) {
      _showSnack('文档解析失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isPickingLectureFile = false);
      }
    }
  }

  void _fillSampleLecture() {
    setState(() {
      _extractedDocMeta = const ExtractedDocumentResult(
        text: AiGeneratorService.sampleLectureMaterial,
        fileName: '制药工艺热安全示例讲义.md',
        extension: 'md',
      );
      _lectureInputController.text = AiGeneratorService.sampleLectureMaterial;
      _genNewTitleController.text = '制药工艺热安全讲义精编';
    });
  }

  void _runOfflineGeneration() {
    final text = _lectureInputController.text.trim();
    if (text.isEmpty) {
      _showSnack('请先上传 PDF/讲义文件或粘贴复习笔记文本', isError: true);
      return;
    }

    final defaultChap = _extractedDocMeta?.fileName.replaceFirst(
      RegExp(r'\.[^.]+$'),
      '',
    );
    final cards = AiGeneratorService.generateQuestionsOffline(
      sourceText: text,
      count: _targetQuestionCount,
      preference: _questionPreference,
      selectedTypes: Set<QuestionType>.from(_selectedQuestionTypes),
      deckId: 'preview_offline',
      defaultChapter: defaultChap,
    );

    setState(() {
      _generatedQuestions = List<Question>.from(cards);
      _expandedGenQuestionIds
        ..clear()
        ..addAll(cards.take(3).map((q) => q.id));
    });

    if (cards.isEmpty) {
      _showSnack('未从文本中提炼出足够知识点，请补充更多讲义内容', isError: true);
    } else {
      _showSnack('已免 Key 快速提炼出 ${cards.length} 张学习题卡！');
    }
  }

  Future<void> _runAiGeneration() async {
    final text = _lectureInputController.text.trim();
    if (text.isEmpty) {
      _showSnack('请先上传 PDF/讲义文件或粘贴复习笔记文本', isError: true);
      return;
    }

    if (!widget.appState.settings.hasAiKey) {
      final configured = await _showQuickAiConfigDialog();
      if (configured != true || !widget.appState.settings.hasAiKey) {
        return;
      }
    }

    setState(() => _isGeneratingAi = true);
    try {
      final defaultChap = _extractedDocMeta?.fileName.replaceFirst(
        RegExp(r'\.[^.]+$'),
        '',
      );
      final cards = await AiGeneratorService.generateQuestionsWithAi(
        sourceText: text,
        settings: widget.appState.settings,
        count: _targetQuestionCount,
        preference: _questionPreference,
        selectedTypes: Set<QuestionType>.from(_selectedQuestionTypes),
        deckId: 'preview_ai',
        defaultChapter: defaultChap,
      );

      if (!mounted) return;
      setState(() {
        _generatedQuestions = List<Question>.from(cards);
        _expandedGenQuestionIds
          ..clear()
          ..addAll(cards.take(3).map((q) => q.id));
      });
      _showSnack('AI 已成功提炼出 ${cards.length} 道高质量题目！');
    } catch (e) {
      _showSnack('$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isGeneratingAi = false);
      }
    }
  }

  Future<bool?> _showQuickAiConfigDialog() {
    final current = widget.appState.settings;
    var preset = current.aiPreset;
    final urlCtrl = TextEditingController(text: current.aiBaseUrl);
    final modelCtrl = TextEditingController(text: current.aiModel);
    final keyCtrl = TextEditingController(text: current.aiApiKey);
    var obscure = true;

    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final accent = isDark
                ? AppColors.darkPrimaryGreen
                : AppColors.primaryGreen;

            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: accent, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '配置 AI 大模型接口',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '兼容 DeepSeek、Google Gemini、硅基流动与 OpenAI 接口。密钥仅加密保存在您的设备本地。',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AiProviderPreset.values.map((p) {
                          final selected = preset == p;
                          return ChoiceChip(
                            label: Text(
                              p == AiProviderPreset.gemini
                                  ? 'Gemini'
                                  : (p == AiProviderPreset.siliconflow
                                        ? '硅基流动'
                                        : (p == AiProviderPreset.custom
                                              ? '自定义'
                                              : p.label)),
                            ),
                            selected: selected,
                            onSelected: (_) {
                              setModalState(() {
                                preset = p;
                                if (p != AiProviderPreset.custom) {
                                  urlCtrl.text = p.defaultBaseUrl;
                                  modelCtrl.text = p.defaultModel;
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: keyCtrl,
                        obscureText: obscure,
                        decoration: InputDecoration(
                          labelText: 'API Key（必填）',
                          hintText: 'sk-...',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setModalState(() => obscure = !obscure),
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: urlCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Base URL',
                          hintText: 'https://api.deepseek.com/v1',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: '模型名称 (Model)',
                          hintText: 'deepseek-chat / gemini-2.5-flash',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('稍后再说（用免 Key 制卡）'),
                ),
                FilledButton(
                  onPressed: () async {
                    final key = keyCtrl.text.trim();
                    if (key.isEmpty) {
                      _showSnack('请输入有效的 API Key', isError: true);
                      return;
                    }
                    final updated = widget.appState.settings.copyWith(
                      aiPreset: preset,
                      aiApiKey: key,
                      aiBaseUrl: urlCtrl.text.trim().isEmpty
                          ? preset.defaultBaseUrl
                          : urlCtrl.text.trim(),
                      aiModel: modelCtrl.text.trim().isEmpty
                          ? preset.defaultModel
                          : modelCtrl.text.trim(),
                    );
                    await widget.appState.updateSettings(updated);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(true);
                    }
                  },
                  child: const Text('保存配置'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Mode 3 Actions: Export & Copy / Save File
  // ---------------------------------------------------------------------------

  String _buildExportContent(StudyDeck deck) {
    switch (_exportFormat) {
      case _ExportFormat.markdown:
        return ImportService.exportDeckToMarkdown(deck);
      case _ExportFormat.json:
        return ImportService.exportDeckToJson(deck, pretty: true);
    }
  }

  Future<void> _copyExportToClipboard(StudyDeck deck) async {
    final content = _buildExportContent(deck);
    await Clipboard.setData(ClipboardData(text: content));
    _showSnack(
      '已复制《${deck.title}》${_exportFormat == _ExportFormat.markdown ? 'Markdown' : 'JSON'} 备份（共 ${deck.questions.length} 题）到剪贴板！',
    );
  }

  Future<void> _saveExportToLocalFile(StudyDeck deck) async {
    final content = _buildExportContent(deck);
    final ext = _exportFormat == _ExportFormat.markdown ? 'md' : 'json';
    final safeName = deck.title
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    final fileName = '${safeName.isEmpty ? 'qingti_deck' : safeName}.$ext';

    try {
      final bytes = Uint8List.fromList(utf8.encode(content));
      final savedUri = await FilePicker.saveFile(
        dialogTitle: '导出题库备份文件',
        fileName: fileName,
        bytes: bytes,
        mimeType: ext == 'json' ? 'application/json' : 'text/markdown',
      );
      if (savedUri != null) {
        _showSnack('已成功导出文件：$fileName');
      }
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: content));
      _showSnack('当前环境不支持直接写盘，已自动为您复制到剪贴板！');
    }
  }

  // ---------------------------------------------------------------------------
  // Build UI (Responsive iPhone Single-Pane & iPad Split-Pane Eye-Care Theme)
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        _syncSelectedDeckIds();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bg = isDark
            ? AppColors.darkBackground
            : AppColors.lightBackground;
        final canPop = Navigator.of(context).canPop();

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: bg,
            automaticallyImplyLeading: canPop,
            title: const Text(
              '导入资料与智能出题',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: _buildTopModeSegment(isDark),
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 900;
                      switch (_activeMode) {
                        case _ImportTabMode.questionBank:
                          return _buildQuestionBankMode(isWide, isDark);
                        case _ImportTabMode.lectureToCards:
                          return _buildLectureGeneratorMode(isWide, isDark);
                        case _ImportTabMode.exportBackup:
                          return _buildExportBackupMode(isWide, isDark);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopModeSegment(bool isDark) {
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkDivider : AppColors.divider;
    final activeBg = isDark
        ? AppColors.darkBadgeGreen
        : AppColors.primaryGreen;
    final inactiveText = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: _ImportTabMode.values.map((mode) {
          final selected = _activeMode == mode;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _activeMode = mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                decoration: BoxDecoration(
                  color: selected ? activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      mode.icon,
                      size: 16,
                      color: selected ? Colors.white : inactiveText,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        mode.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? Colors.white : inactiveText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Mode 1 View: Direct Question Bank Import
  // ---------------------------------------------------------------------------

  Widget _buildQuestionBankMode(bool isWide, bool isDark) {
    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [_buildBankInputCard(isDark)],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 6,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: _buildBankPreviewWidgets(isDark, showEmptyHint: true),
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
          children: [
            _buildBankInputCard(isDark),
            const SizedBox(height: 16),
            ..._buildBankPreviewWidgets(isDark, showEmptyHint: false),
          ],
        ),
      ),
    );
  }

  Widget _buildBankInputCard(bool isDark) {
    final accent = isDark
        ? AppColors.darkPrimaryGreen
        : AppColors.primaryGreen;
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.library_books_outlined, color: accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '导入现成题库（Word / JSON / TXT / MD / CSV / PDF）',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '支持从 iPhone / iPad「文件 App · iCloud Drive · 微信另存文件」选取 Word (.docx/.doc)、JSON、CSV、TXT、MD、PDF 题库，或直接粘贴内容即时识别。',
            style: TextStyle(fontSize: 13, height: 1.45, color: secondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _isPickingBankFile ? null : _pickQuestionBankFile,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _isPickingBankFile
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('选择本地文件（Word / JSON / 文本）'),
              ),
              OutlinedButton.icon(
                onPressed: _pasteClipboardAndParse,
                icon: const Icon(Icons.content_paste_rounded, size: 17),
                label: const Text('粘贴剪贴板'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    _fillSampleTemplate(ImportFormat.txtOrMarkdown),
                icon: const Icon(Icons.assignment_returned_outlined, size: 18),
                label: const Text('填入示例格式模板'),
              ),
              PopupMenuButton<ImportFormat>(
                tooltip: '切换其他格式示例',
                onSelected: _fillSampleTemplate,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: ImportFormat.txtOrMarkdown,
                    child: Text('填入 Markdown / TXT 综合模板'),
                  ),
                  PopupMenuItem(
                    value: ImportFormat.csv,
                    child: Text('填入 CSV 表格模板'),
                  ),
                  PopupMenuItem(
                    value: ImportFormat.json,
                    child: Text('填入 JSON 结构模板'),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? AppColors.darkDivider : AppColors.divider,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '更多模板',
                        style: TextStyle(fontSize: 12.5, color: secondary),
                      ),
                      Icon(Icons.arrow_drop_down, size: 18, color: secondary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_pickedBankFileName != null) ...[
            const SizedBox(height: 10),
            _InfoPill(
              isDark: isDark,
              icon: Icons.insert_drive_file_outlined,
              label: '已加载文件：$_pickedBankFileName',
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '解析格式：',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
              ...ImportFormat.values.map((fmt) {
                return ChoiceChip(
                  label: Text(fmt.label, style: const TextStyle(fontSize: 12.5)),
                  selected: _selectedImportFormat == fmt,
                  onSelected: (_) {
                    setState(() => _selectedImportFormat = fmt);
                    if (_bankInputController.text.trim().isNotEmpty) {
                      _runBankParsePreview();
                    }
                  },
                );
              }),
            ],
          ),
          const SizedBox(height: 12),
          if (_bankPreviewQuestions.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkAnswerCard
                    : AppColors.answerCardMint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? AppColors.darkAnswerBorder
                      : AppColors.answerCardBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: accent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '已识别 ${_bankPreviewQuestions.length} 道题（${_detectedFormat.label}）',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => _saveImportedQuestions(
                      questions: _bankPreviewQuestions,
                      saveToExisting: _bankSaveToExisting,
                      targetDeckId: _bankTargetDeckId,
                      newTitle: _bankNewTitleController.text,
                      newCategory: _bankNewCategoryController.text,
                      onSavedClear: () {
                        setState(() {
                          _bankPreviewQuestions.clear();
                          _expandedBankQuestionIds.clear();
                        });
                      },
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('立即入库', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ] else if (_parseWarnings.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.errorCoral.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.errorCoral,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _parseWarnings.first,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.errorCoral,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _bankInputController,
            minLines: 8,
            maxLines: 15,
            onChanged: _onBankTextChanged,
            style: const TextStyle(fontSize: 13.5, height: 1.5),
            decoration: InputDecoration(
              hintText:
                  '可直接在此粘贴题目内容，例如：\n第 1 章 绪论\n1. [思考题] 制药过程事故有哪些特点？\n参考答案：\n诱因多：...\n发展快：...',
              filled: true,
              fillColor: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? AppColors.darkDivider : AppColors.divider,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? AppColors.darkDivider : AppColors.divider,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '当前共 ${_bankInputController.text.trim().runes.length} 字',
                style: TextStyle(fontSize: 12, color: secondary),
              ),
              const Spacer(),
              if (_bankInputController.text.isNotEmpty)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _bankInputController.clear();
                      _pickedBankFileName = null;
                      _bankPreviewQuestions.clear();
                      _parseWarnings = const [];
                    });
                  },
                  icon: const Icon(Icons.clear_all_rounded, size: 17),
                  label: const Text('清空'),
                ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: _runBankParsePreview,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: isDark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 11,
                  ),
                ),
                icon: const Icon(Icons.manage_search_rounded, size: 19),
                label: const Text(
                  '智能解析预览',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBankPreviewWidgets(
    bool isDark, {
    required bool showEmptyHint,
  }) {
    if (_bankPreviewQuestions.isEmpty) {
      if (!showEmptyHint && _parseWarnings.isEmpty) return const [];
      return [
        _EmptyPreviewPlaceholder(
          isDark: isDark,
          icon: Icons.preview_rounded,
          title: '实时解析预览区',
          subtitle: _parseWarnings.isNotEmpty
              ? _parseWarnings.join('\n')
              : '在左侧选择文件、粘贴文本或点击「填入示例格式模板」，即可在此预览识别出的章节、题型分布与护眼分点题卡。',
        ),
      ];
    }

    return [
      _buildPreviewSummaryAndSaveCard(
        isDark: isDark,
        questions: _bankPreviewQuestions,
        badgeLabel: '已按 ${_detectedFormat.label} 解析',
        warnings: _parseWarnings,
        saveToExisting: _bankSaveToExisting,
        onToggleSaveTarget: (toExisting) =>
            setState(() => _bankSaveToExisting = toExisting),
        targetDeckId: _bankTargetDeckId,
        onSelectTargetDeck: (id) => setState(() => _bankTargetDeckId = id),
        titleController: _bankNewTitleController,
        categoryController: _bankNewCategoryController,
        onConfirmSave: () => _saveImportedQuestions(
          questions: _bankPreviewQuestions,
          saveToExisting: _bankSaveToExisting,
          targetDeckId: _bankTargetDeckId,
          newTitle: _bankNewTitleController.text,
          newCategory: _bankNewCategoryController.text,
          onSavedClear: () {
            setState(() {
              _bankPreviewQuestions.clear();
              _expandedBankQuestionIds.clear();
            });
          },
        ),
      ),
      const SizedBox(height: 12),
      ...List.generate(_bankPreviewQuestions.length, (idx) {
        final q = _bankPreviewQuestions[idx];
        final expanded = _expandedBankQuestionIds.contains(q.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _QuestionPreviewCard(
            index: idx + 1,
            question: q,
            isDark: isDark,
            expanded: expanded,
            onToggleExpand: () {
              setState(() {
                if (expanded) {
                  _expandedBankQuestionIds.remove(q.id);
                } else {
                  _expandedBankQuestionIds.add(q.id);
                }
              });
            },
            onDelete: () {
              setState(() {
                _bankPreviewQuestions.removeAt(idx);
                _expandedBankQuestionIds.remove(q.id);
              });
            },
          ),
        );
      }),
    ];
  }

  // ---------------------------------------------------------------------------
  // Mode 2 View: Lecture / PDF Smart Question Generator (AI + Key-Free Offline)
  // ---------------------------------------------------------------------------

  Widget _buildLectureGeneratorMode(bool isWide, bool isDark) {
    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [_buildLectureInputAndControlsCard(isDark)],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 6,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: _buildGeneratedPreviewWidgets(
                  isDark,
                  showEmptyHint: true,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
          children: [
            _buildLectureInputAndControlsCard(isDark),
            const SizedBox(height: 16),
            ..._buildGeneratedPreviewWidgets(isDark, showEmptyHint: false),
          ],
        ),
      ),
    );
  }

  Widget _buildLectureInputAndControlsCard(bool isDark) {
    final accent = isDark
        ? AppColors.darkPrimaryGreen
        : AppColors.primaryGreen;
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final settings = widget.appState.settings;
    final charCount = _lectureInputController.text.trim().runes.length;

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '导入讲义 / Word / PDF 智能提炼出题',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '上传课程 Word (.docx/.doc)、PDF 讲义或粘贴课堂笔记，既可调用 AI 大模型深度命题，也可免 API Key 使用本地规则一键生成背诵题卡。',
            style: TextStyle(fontSize: 13, height: 1.45, color: secondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _isPickingLectureFile ? null : _pickLectureFile,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _isPickingLectureFile
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('上传 Word / PDF / MD / TXT 讲义'),
              ),
              OutlinedButton.icon(
                onPressed: _fillSampleLecture,
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                label: const Text('填入示例复习讲义'),
              ),
            ],
          ),
          if (_extractedDocMeta != null) ...[
            const SizedBox(height: 10),
            _InfoPill(
              isDark: isDark,
              icon: _extractedDocMeta!.extension == 'pdf'
                  ? Icons.picture_as_pdf_rounded
                  : Icons.description_outlined,
              label: _extractedDocMeta!.pageCount != null
                  ? '${_extractedDocMeta!.fileName} · 共 ${_extractedDocMeta!.pageCount} 页 · $charCount 字'
                  : '${_extractedDocMeta!.fileName} · 共 $charCount 字',
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _lectureInputController,
            minLines: 7,
            maxLines: 13,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5, height: 1.5),
            decoration: InputDecoration(
              hintText:
                  '在此粘贴课堂笔记、教材章节或上传 PDF 自动提取文字（提取后可自由增删编辑）…',
              filled: true,
              fillColor: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? AppColors.darkDivider : AppColors.divider,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? AppColors.darkDivider : AppColors.divider,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  charCount > 10000
                      ? '当前 $charCount 字（AI 出题将自动分段抽样覆盖全文章节）'
                      : '当前 $charCount 字',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
              ),
              if (_lectureInputController.text.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _lectureInputController.clear();
                      _extractedDocMeta = null;
                    });
                  },
                  child: const Text('清空文本', style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
          const Divider(height: 20),
          Text(
            '出题数量',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AiGeneratorService.supportedCounts.map((cnt) {
              return ChoiceChip(
                label: Text('$cnt 题'),
                selected: _targetQuestionCount == cnt,
                onSelected: (_) => setState(() => _targetQuestionCount = cnt),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Text(
            '题型组合偏好',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: QuestionPreference.values.map((pref) {
              return ChoiceChip(
                label: Text(pref.label),
                selected: _questionPreference == pref,
                onSelected: (_) {
                  setState(() {
                    _questionPreference = pref;
                    _selectedQuestionTypes
                      ..clear()
                      ..addAll(AiGeneratorService.defaultTypesForPreference(pref));
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                '包含题型（可多选）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '已选 ${_selectedQuestionTypes.length} 种',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              const Spacer(),
              if (_selectedQuestionTypes.length < QuestionType.values.length)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedQuestionTypes.addAll(QuestionType.values);
                    });
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('全选', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: QuestionType.values.map((type) {
              final isSelected = _selectedQuestionTypes.contains(type);
              return FilterChip(
                label: Text(type.label, style: const TextStyle(fontSize: 12.5)),
                selected: isSelected,
                onSelected: (checked) {
                  if (!checked && _selectedQuestionTypes.length <= 1) {
                    _showSnack('请至少保留一种出题题型', isError: true);
                    return;
                  }
                  setState(() {
                    if (checked) {
                      _selectedQuestionTypes.add(type);
                    } else {
                      _selectedQuestionTypes.remove(type);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkAnswerCard
                  : AppColors.answerCardMint.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? AppColors.darkAnswerBorder
                    : AppColors.answerCardBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  settings.hasAiKey
                      ? Icons.verified_rounded
                      : Icons.key_outlined,
                  size: 17,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    settings.hasAiKey
                        ? 'AI 接口已就绪：${settings.aiPreset.label} (${settings.aiModel})'
                        : '未填写 AI API Key（可点右侧快捷配置，或直接用免 Key 本地制卡）',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                TextButton(
                  onPressed: _showQuickAiConfigDialog,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(settings.hasAiKey ? '修改配置' : '快捷填 Key'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _isGeneratingAi ? null : _runAiGeneration,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                ),
                icon: _isGeneratingAi
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(
                  _isGeneratingAi ? 'AI 正在深度命题…' : 'AI 智能提炼出题',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isGeneratingAi ? null : _runOfflineGeneration,
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.bolt_rounded, size: 19),
                label: const Text(
                  '本地规则免 Key 快速制卡',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildGeneratedPreviewWidgets(
    bool isDark, {
    required bool showEmptyHint,
  }) {
    if (_generatedQuestions.isEmpty) {
      if (!showEmptyHint) return const [];
      return [
        _EmptyPreviewPlaceholder(
          isDark: isDark,
          icon: Icons.auto_awesome_motion_rounded,
          title: '智能出题预览区',
          subtitle:
              '上传 PDF / 讲义或点击「填入示例复习讲义」，然后选择「✨ AI 智能提炼出题」或「⚡ 本地规则免 Key 快速制卡」，生成的题卡将在此实时呈现。',
        ),
      ];
    }

    return [
      _buildPreviewSummaryAndSaveCard(
        isDark: isDark,
        questions: _generatedQuestions,
        badgeLabel: '智能提炼预览',
        warnings: const [],
        saveToExisting: _genSaveToExisting,
        onToggleSaveTarget: (toExisting) =>
            setState(() => _genSaveToExisting = toExisting),
        targetDeckId: _genTargetDeckId,
        onSelectTargetDeck: (id) => setState(() => _genTargetDeckId = id),
        titleController: _genNewTitleController,
        categoryController: _genNewCategoryController,
        onConfirmSave: () => _saveImportedQuestions(
          questions: _generatedQuestions,
          saveToExisting: _genSaveToExisting,
          targetDeckId: _genTargetDeckId,
          newTitle: _genNewTitleController.text,
          newCategory: _genNewCategoryController.text,
          onSavedClear: () {
            setState(() {
              _generatedQuestions.clear();
              _expandedGenQuestionIds.clear();
            });
          },
        ),
      ),
      const SizedBox(height: 12),
      ...List.generate(_generatedQuestions.length, (idx) {
        final q = _generatedQuestions[idx];
        final expanded = _expandedGenQuestionIds.contains(q.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _QuestionPreviewCard(
            index: idx + 1,
            question: q,
            isDark: isDark,
            expanded: expanded,
            onToggleExpand: () {
              setState(() {
                if (expanded) {
                  _expandedGenQuestionIds.remove(q.id);
                } else {
                  _expandedGenQuestionIds.add(q.id);
                }
              });
            },
            onDelete: () {
              setState(() {
                _generatedQuestions.removeAt(idx);
                _expandedGenQuestionIds.remove(q.id);
              });
            },
          ),
        );
      }),
    ];
  }

  // ---------------------------------------------------------------------------
  // Mode 3 View: Deck Export & Backup
  // ---------------------------------------------------------------------------

  Widget _buildExportBackupMode(bool isWide, bool isDark) {
    final decks = widget.appState.decks;
    if (decks.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _EmptyPreviewPlaceholder(
              isDark: isDark,
              icon: Icons.inventory_2_outlined,
              title: '暂无可导出的题库',
              subtitle: '请先导入题库或在首页恢复示例题库后再导出备份。',
            ),
          ),
        ),
      );
    }

    final selectedDeck =
        decks.firstWhere(
          (d) => d.id == _exportDeckId,
          orElse: () => decks.first,
        );
    final exportText = _buildExportContent(selectedDeck);
    final previewSnippet = exportText.length > 6000
        ? '${exportText.substring(0, 6000)}\n\n...（预览已折叠，点击「复制」或「导出文件」可获取全部 ${exportText.length} 字符完整备份）'
        : exportText;

    final controlsCard = _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.ios_share_rounded,
                color: isDark
                    ? AppColors.darkPrimaryGreen
                    : AppColors.primaryGreen,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '题库导出与跨设备备份',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '一键导出为 Markdown 或 JSON，方便在 iPhone 与 iPad 之间通过通用剪贴板、备忘录或 iCloud 文件无损同步。',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '选择要导出的题库',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _buildDeckDropdown(
            isDark: isDark,
            value: selectedDeck.id,
            onChanged: (val) => setState(() => _exportDeckId = val),
          ),
          const SizedBox(height: 16),
          const Text(
            '选择备份格式',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: _ExportFormat.values.map((fmt) {
              return ChoiceChip(
                label: Text(fmt.label),
                selected: _exportFormat == fmt,
                onSelected: (_) => setState(() => _exportFormat = fmt),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => _copyExportToClipboard(selectedDeck),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text(
                  '一键复制到剪贴板',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _saveExportToLocalFile(selectedDeck),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('保存为本地文件'),
              ),
            ],
          ),
        ],
      ),
    );

    final previewCard = _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '《${selectedDeck.title}》预览（${selectedDeck.questions.length} 题 · ${selectedDeck.chapters.length} 章）',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${exportText.runes.length} 字',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? AppColors.darkDivider : AppColors.divider,
              ),
            ),
            child: SelectableText(
              previewSnippet,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.55,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );

    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 4,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [controlsCard],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 6,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [previewCard],
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
          children: [
            controlsCard,
            const SizedBox(height: 16),
            previewCard,
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shared Sub-Widgets: Save Panel, Deck Dropdown & Preview Cards
  // ---------------------------------------------------------------------------

  Widget _buildPreviewSummaryAndSaveCard({
    required bool isDark,
    required List<Question> questions,
    required String badgeLabel,
    required List<String> warnings,
    required bool saveToExisting,
    required ValueChanged<bool> onToggleSaveTarget,
    required String? targetDeckId,
    required ValueChanged<String?> onSelectTargetDeck,
    required TextEditingController titleController,
    required TextEditingController categoryController,
    required VoidCallback onConfirmSave,
  }) {
    final chapters = <String>{};
    final typeCounts = <QuestionType, int>{};
    for (final q in questions) {
      chapters.add(q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim());
      typeCounts[q.type] = (typeCounts[q.type] ?? 0) + 1;
    }

    final accent = isDark
        ? AppColors.darkPrimaryGreen
        : AppColors.primaryGreen;
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final hasExistingDecks = widget.appState.decks.isNotEmpty;

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkAnswerCard
                      : AppColors.answerCardMint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              Text(
                '共 ${questions.length} 题 · ${chapters.length} 个章节',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: typeCounts.entries.map((e) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkBackground
                      : AppColors.lightBackground,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark ? AppColors.darkDivider : AppColors.divider,
                  ),
                ),
                child: Text(
                  '${e.key.label} ${e.value}',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
              );
            }).toList(),
          ),
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                warnings.take(3).join('\n'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.warningAmber,
                ),
              ),
            ),
          ],
          const Divider(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('创建为新题库'),
                selected: !saveToExisting,
                onSelected: (_) => onToggleSaveTarget(false),
              ),
              if (hasExistingDecks)
                ChoiceChip(
                  label: const Text('追加到现有题库'),
                  selected: saveToExisting,
                  onSelected: (_) => onToggleSaveTarget(true),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (!saveToExisting) ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: '新题库名称',
                      hintText: '例如：制药工程安全期末题库',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: categoryController,
                    decoration: const InputDecoration(
                      labelText: '分类标签',
                      hintText: '专业课程',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ['专业课程', '考研复习', '资格证考', '课堂笔记'].map((cat) {
                return ActionChip(
                  label: Text(cat, style: const TextStyle(fontSize: 11.5)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => categoryController.text = cat),
                );
              }).toList(),
            ),
          ] else if (hasExistingDecks) ...[
            _buildDeckDropdown(
              isDark: isDark,
              value: targetDeckId ?? widget.appState.decks.first.id,
              onChanged: onSelectTargetDeck,
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onConfirmSave,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.library_add_check_rounded, size: 19),
              label: Text(
                saveToExisting
                    ? '并入所选题库（共 ${questions.length} 题）'
                    : '保存为新题库（共 ${questions.length} 题）',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeckDropdown({
    required bool isDark,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    final decks = widget.appState.decks;
    final safeValue = decks.any((d) => d.id == value) ? value : decks.first.id;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.divider,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          items: decks.map((d) {
            return DropdownMenuItem<String>(
              value: d.id,
              child: Text(
                '${d.title}（${d.questions.length} 题 · ${d.category}）',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Visual Components Matching Reference Screenshot (Forest Green + Mint Card)
// -----------------------------------------------------------------------------

class _SectionCard extends StatelessWidget {
  final Widget child;
  final bool isDark;

  const _SectionCard({required this.child, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.divider,
        ),
      ),
      child: child,
    );
  }
}

class _InfoPill extends StatelessWidget {
  final bool isDark;
  final IconData icon;
  final String label;

  const _InfoPill({
    required this.isDark,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final accent = isDark
        ? AppColors.darkPrimaryGreen
        : AppColors.primaryGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkAnswerCard : AppColors.answerCardMint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? AppColors.darkAnswerBorder
              : AppColors.answerCardBorder,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPreviewPlaceholder extends StatelessWidget {
  final bool isDark;
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyPreviewPlaceholder({
    required this.isDark,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.divider,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 40,
            color: isDark
                ? AppColors.darkPrimaryGreen
                : AppColors.primaryGreen.withValues(alpha: 0.75),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.5, color: secondary),
          ),
        ],
      ),
    );
  }
}

class _QuestionPreviewCard extends StatelessWidget {
  final int index;
  final Question question;
  final bool isDark;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onDelete;

  const _QuestionPreviewCard({
    required this.index,
    required this.question,
    required this.isDark,
    required this.expanded,
    required this.onToggleExpand,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final badgeBg = isDark
        ? AppColors.darkBadgeGreen
        : AppColors.primaryGreen;
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final mintBg = isDark
        ? AppColors.darkAnswerCard
        : AppColors.answerCardMint;
    final mintBorder = isDark
        ? AppColors.darkAnswerBorder
        : AppColors.answerCardBorder;
    final points = question.effectiveAnswerPoints;

    return Container(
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
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onToggleExpand,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '#$index',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? AppColors.darkPrimaryGreen
                                    : AppColors.primaryGreen,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                question.type.label,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            Text(
                              question.chapter,
                              style: TextStyle(fontSize: 12, color: secondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          question.stem,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: expanded ? '收起详情' : '展开答案',
                    visualDensity: VisualDensity.compact,
                    onPressed: onToggleExpand,
                    icon: Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: secondary,
                    ),
                  ),
                  IconButton(
                    tooltip: '移除此题',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: AppColors.errorCoral,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (question.effectiveOptions.isNotEmpty) ...[
                    ...question.effectiveOptions.map((opt) {
                      final isCorrect =
                          question.correctOptionLabels.contains(
                            opt.label.toUpperCase(),
                          ) ||
                          (question.type == QuestionType.trueFalse &&
                              question.correctOptionLabels.isEmpty &&
                              question.trueFalseCorrectValue != null &&
                              ((question.trueFalseCorrectValue! &&
                                      opt.label.toUpperCase() == 'A') ||
                                  (!question.trueFalseCorrectValue! &&
                                      opt.label.toUpperCase() == 'B')));
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isCorrect
                              ? mintBg
                              : (isDark
                                    ? AppColors.darkBackground
                                    : AppColors.lightBackground),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCorrect
                                ? (isDark
                                      ? AppColors.darkPrimaryGreen
                                      : AppColors.primaryGreen)
                                : (isDark
                                      ? AppColors.darkDivider
                                      : AppColors.divider),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${opt.label}. ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isCorrect
                                    ? (isDark
                                          ? AppColors.darkPrimaryGreen
                                          : AppColors.primaryGreen)
                                    : null,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                opt.text,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.4,
                                ),
                              ),
                            ),
                            if (isCorrect)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 17,
                                color: isDark
                                    ? AppColors.darkPrimaryGreen
                                    : AppColors.primaryGreen,
                              ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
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
                            const Text(
                              '参考答案',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (question.type == QuestionType.trueFalse &&
                                question.trueFalseCorrectValue != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: question.trueFalseCorrectValue!
                                      ? (isDark
                                            ? AppColors.darkBadgeGreen
                                            : AppColors.primaryGreen)
                                      : AppColors.errorCoral,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  question.trueFalseCorrectValue!
                                      ? '✓ 正确'
                                      : '✕ 错误',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (question.type == QuestionType.fillBlank &&
                            question.effectiveBlankAnswers.isNotEmpty)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: List.generate(
                              question.effectiveBlankAnswers.length,
                              (bIdx) {
                                final ans = question.effectiveBlankAnswers[bIdx];
                                final accent = isDark
                                    ? AppColors.darkPrimaryGreen
                                    : AppColors.primaryGreen;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.darkSurface
                                        : AppColors.lightSurface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: mintBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '第 ${bIdx + 1} 空',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          ans,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          )
                        else if (points.isNotEmpty)
                          ...List.generate(points.length, (pIdx) {
                            final pt = points[pIdx];
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: pIdx + 1 < points.length ? 8 : 0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pt.title,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    pt.detail,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          })
                        else
                          Text(
                            question.displayAnswerSummary,
                            style: const TextStyle(fontSize: 13.5, height: 1.45),
                          ),
                        if (question.explanation.trim().isNotEmpty) ...[
                          const Divider(height: 16),
                          Text(
                            '解析：${question.explanation.trim()}',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
