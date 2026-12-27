import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/deck.dart';
import '../models/question.dart';

enum ImportFormat {
  auto('自动识别'),
  txtOrMarkdown('TXT / Markdown'),
  csv('CSV 表格'),
  json('JSON 数据');

  final String label;
  const ImportFormat(this.label);
}

class ExtractedDocumentResult {
  final String text;
  final int? pageCount;
  final String fileName;
  final String extension;

  const ExtractedDocumentResult({
    required this.text,
    required this.fileName,
    required this.extension,
    this.pageCount,
  });

  int get charCount => text.trim().runes.length;
}

class ImportParseResult {
  final String? suggestedTitle;
  final String? suggestedCategory;
  final String? suggestedSubtitle;
  final List<Question> questions;
  final ImportFormat detectedFormat;
  final List<String> warnings;

  const ImportParseResult({
    required this.questions,
    required this.detectedFormat,
    this.suggestedTitle,
    this.suggestedCategory,
    this.suggestedSubtitle,
    this.warnings = const [],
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

  Map<QuestionType, int> get typeDistribution {
    final counts = <QuestionType, int>{};
    for (final q in questions) {
      counts[q.type] = (counts[q.type] ?? 0) + 1;
    }
    return counts;
  }
}

enum _ParseSection { stem, options, answer, explanation }

class _DraftQuestion {
  String chapter;
  QuestionType? explicitType;
  final List<String> stemLines = [];
  final List<QuestionOption> options = [];
  final List<String> answerLines = [];
  final List<String> explanationLines = [];
  String? inlineParenAnswer;

  _DraftQuestion({required this.chapter, this.explicitType});

  bool get hasContent => stemLines.any((l) => l.trim().isNotEmpty);
}

class ImportService {
  const ImportService._();

  // ---------------------------------------------------------------------------
  // Built-in Sample Templates for One-Tap User Experience
  // ---------------------------------------------------------------------------

  static const String sampleMarkdownTemplate = '''# 制药工程安全复习题库
> 分类：专业课程
> 简介：涵盖绪论与反应热风险评估高频考点

## 第 1 章  绪论

1. [思考题] 制药过程事故可体现出哪些特点？
参考答案：
诱因多：多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。
发展快：反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。
影响广：毒物和污染物可随空气、水体扩散，危及人员和周边环境。
解析：记忆口诀「诱因多、发展快、影响广」，分别对应生产组织、动力学特征与后果扩散。

2. [单选题] 制药工业生产中，下列哪项是间歇式反应工艺最突出的安全风险来源？
A. 公用工程水电消耗恒定不变
B. 人工频繁投料、切换品种与非稳态热积累
C. 全封闭管道连续稳态无切换运行
D. 仅使用常温常压水相稀释工序
答案：B
解析：多品种间歇釜式操作人工介入多、工艺参数动态变化大，易误投料或热失控。

3. [多选题] 制药过程本质安全设计（ISD）通常遵循哪些核心原则？
A. 最小化（Minimize）：减少危险物料在线存量
B. 替代（Substitute）：用低毒高闪点溶剂替代高危溶剂
C. 缓和（Moderate）：在更温和的温压条件下反应
D. 简化（Simplify）：消除不必要的复杂管路与误操作点
答案：ABCD

## 第 2 章  反应热风险评估

4. [判断题] 微通道连续流反应器持液量极小、传热能力强，非常适合强放热硝化工艺的本质安全改造。
答案：正确
解析：微反应器在线持液量可降至传统反应釜的千分之一以下，显著削减失控后果。

5. [名词解释] 最大合成反应温度（MTSR）
参考答案：
核心定义：在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度。
工程意义：MTSR 是判断失控合成反应是否会进一步触发二次分解反应的关键温度阈值。
''';

  static const String sampleCsvTemplate =
      '章节,题型,题干,选项A,选项B,选项C,选项D,答案,解析\n'
      '第 1 章 绪论,思考题,制药过程事故可体现出哪些特点？,,,,,"诱因多：多品种间歇生产易引起误投料；\n发展快：反应失控导致温压骤升；\n影响广：毒物扩散危及人员和环境。",记忆口诀：诱因多、发展快、影响广\n'
      '第 1 章 绪论,单选题,间歇式反应工艺最突出的安全风险来源是？,水电消耗恒定,人工频繁投料与非稳态热积累,连续稳态无切换,常温水相稀释,B,间歇釜式操作非稳态且人工介入多\n'
      '第 2 章 热风险,判断题,只要反应釜配备了安全阀就无需评估最大绝热温升（ΔTad）。,,,,,错误,安全阀为被动泄放措施，产气过快时可能来不及泄压\n';

  static const String sampleJsonTemplate = '''{
  "title": "制药安全精选示例",
  "category": "专业课程",
  "questions": [
    {
      "chapter": "第 1 章 绪论",
      "type": "thinking",
      "stem": "制药过程事故可体现出哪些特点？",
      "answerPoints": [
        {"title": "诱因多", "detail": "多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。"},
        {"title": "发展快", "detail": "反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。"},
        {"title": "影响广", "detail": "毒物和污染物可随空气、水体扩散，危及人员和周边环境。"}
      ],
      "explanation": "记忆口诀：诱因多、发展快、影响广"
    },
    {
      "chapter": "第 1 章 绪论",
      "type": "singleChoice",
      "stem": "用于测定微量样品分解放热起始温度与分解焓的常用热分析仪器是？",
      "options": [
        {"label": "A", "text": "差示扫描量热仪（DSC）"},
        {"label": "B", "text": "紫外可见分光光度计（UV-Vis）"},
        {"label": "C", "text": "旋光仪"},
        {"label": "D", "text": "崩解时限测定仪"}
      ],
      "correctOptionLabels": ["A"],
      "explanation": "DSC 可用毫克级样品快速筛查热稳定性及分解热。"
    }
  ]
}''';

  // ---------------------------------------------------------------------------
  // Document & PDF Byte Stream Extraction (Web / iOS / iPadOS safe)
  // ---------------------------------------------------------------------------

  static String extractTextFromBytes(
    Uint8List bytes, {
    String fileName = 'document.txt',
  }) {
    return extractDocumentFromBytes(bytes, fileName: fileName).text;
  }

  static ExtractedDocumentResult extractDocumentFromBytes(
    Uint8List bytes, {
    String fileName = 'document.txt',
  }) {
    final lowerName = fileName.trim().toLowerCase();
    final dotIndex = lowerName.lastIndexOf('.');
    final ext = dotIndex >= 0 ? lowerName.substring(dotIndex + 1) : '';

    final isPdfMagic = bytes.length >= 5 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2D; // -

    if (ext == 'pdf' || isPdfMagic) {
      return _extractPdfBytes(bytes, fileName: fileName);
    }

    final decoded = decodeTextBytes(bytes);
    return ExtractedDocumentResult(
      text: _normalizeNewlines(decoded),
      fileName: fileName,
      extension: ext.isEmpty ? 'txt' : ext,
    );
  }

  static ExtractedDocumentResult _extractPdfBytes(
    Uint8List bytes, {
    required String fileName,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('PDF 文件内容为空');
    }
    final document = PdfDocument(inputBytes: bytes);
    try {
      final pageCount = document.pages.count;
      final extractor = PdfTextExtractor(document);
      final pageTexts = <String>[];

      for (var i = 0; i < pageCount; i++) {
        final pageRaw = extractor.extractText(
          startPageIndex: i,
          endPageIndex: i,
        );
        final cleanedPage = _cleanPdfPageText(pageRaw);
        if (cleanedPage.isNotEmpty) {
          pageTexts.add(cleanedPage);
        }
      }

      var combined = pageTexts.join('\n\n');
      if (combined.trim().isEmpty && pageCount > 0) {
        combined = _cleanPdfPageText(extractor.extractText());
      }

      return ExtractedDocumentResult(
        text: combined,
        pageCount: pageCount,
        fileName: fileName,
        extension: 'pdf',
      );
    } finally {
      document.dispose();
    }
  }

  static String _cleanPdfPageText(String raw) {
    final normalized = _normalizeNewlines(raw);
    return normalized
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Decodes UTF-8 (with or without BOM), UTF-16 LE/BE, or Latin-1 fallback.
  static String decodeTextBytes(Uint8List bytes) {
    if (bytes.isEmpty) return '';

    // UTF-8 BOM: EF BB BF
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      final slice = Uint8List.sublistView(bytes, 3);
      try {
        return utf8.decode(slice, allowMalformed: false);
      } catch (_) {
        return utf8.decode(slice, allowMalformed: true);
      }
    }

    // UTF-16 LE BOM: FF FE
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(bytes[i] | (bytes[i + 1] << 8));
      }
      return String.fromCharCodes(units);
    }

    // UTF-16 BE BOM: FE FF
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(units);
    }

    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      // Graceful fallback for non-strict UTF-8 or single-byte encodings
      final malformedDecoded = utf8.decode(bytes, allowMalformed: true);
      final replacementCount =
          '\uFFFD'.allMatches(malformedDecoded).length;
      if (replacementCount * 4 > bytes.length) {
        return latin1.decode(bytes);
      }
      return malformedDecoded;
    }
  }

  static String _normalizeNewlines(String input) {
    var s = input;
    if (s.startsWith('\uFEFF')) {
      s = s.substring(1);
    }
    return s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  // ---------------------------------------------------------------------------
  // Entry Point: Multi-Format Question Bank Parsing
  // ---------------------------------------------------------------------------

  static ImportParseResult parseQuestions(
    String rawContent, {
    ImportFormat format = ImportFormat.auto,
    String? fileName,
    String defaultDeckId = 'imported_deck',
  }) {
    final cleaned = _normalizeNewlines(rawContent).trim();
    if (cleaned.isEmpty) {
      return const ImportParseResult(
        questions: [],
        detectedFormat: ImportFormat.txtOrMarkdown,
        warnings: ['输入内容为空'],
      );
    }

    final targetFormat = format == ImportFormat.auto
        ? detectFormat(cleaned, fileName: fileName)
        : format;

    final fileSuggestedTitle = _suggestTitleFromFileName(fileName);

    switch (targetFormat) {
      case ImportFormat.json:
        final res = parseJson(cleaned, defaultDeckId: defaultDeckId);
        return ImportParseResult(
          questions: res.questions,
          detectedFormat: ImportFormat.json,
          suggestedTitle: res.suggestedTitle ?? fileSuggestedTitle,
          suggestedCategory: res.suggestedCategory,
          suggestedSubtitle: res.suggestedSubtitle,
          warnings: res.warnings,
        );
      case ImportFormat.csv:
        final res = parseCsv(cleaned, defaultDeckId: defaultDeckId);
        return ImportParseResult(
          questions: res.questions,
          detectedFormat: ImportFormat.csv,
          suggestedTitle: res.suggestedTitle ?? fileSuggestedTitle,
          suggestedCategory: res.suggestedCategory,
          suggestedSubtitle: res.suggestedSubtitle,
          warnings: res.warnings,
        );
      case ImportFormat.txtOrMarkdown:
      case ImportFormat.auto:
        final res = parseTxtOrMarkdown(cleaned, defaultDeckId: defaultDeckId);
        return ImportParseResult(
          questions: res.questions,
          detectedFormat: ImportFormat.txtOrMarkdown,
          suggestedTitle: res.suggestedTitle ?? fileSuggestedTitle,
          suggestedCategory: res.suggestedCategory,
          suggestedSubtitle: res.suggestedSubtitle,
          warnings: res.warnings,
        );
    }
  }

  static ImportFormat detectFormat(String content, {String? fileName}) {
    final lowerName = (fileName ?? '').trim().toLowerCase();
    if (lowerName.endsWith('.json')) return ImportFormat.json;
    if (lowerName.endsWith('.csv') || lowerName.endsWith('.tsv')) {
      return ImportFormat.csv;
    }

    final trimmed = _stripMarkdownCodeFence(content.trim());
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      try {
        jsonDecode(trimmed);
        return ImportFormat.json;
      } catch (_) {
        // Fall through if brackets are part of Markdown/TXT like "[单选题] ..."
      }
    }

    if (lowerName.endsWith('.md') || lowerName.endsWith('.markdown')) {
      return ImportFormat.txtOrMarkdown;
    }

    if (_looksLikeCsv(content)) {
      return ImportFormat.csv;
    }

    return ImportFormat.txtOrMarkdown;
  }

  static bool _looksLikeCsv(String content) {
    final lines = content
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return false;

    final firstLine = lines.first;
    // Never classify Markdown headings, chapter lines, or numbered questions as CSV
    if (RegExp(
      r'^(?:#{1,6}\s|>\s|第\s*[0-9一二三四五六七八九十百零]+\s*[章节篇单元]|(?:\d+[\.\、\)]|[\(\[【][^\]】\)]+[\]】\)]|Q\d*[:：\.]))',
      caseSensitive: false,
    ).hasMatch(firstLine)) {
      return false;
    }

    // Check if first row contains recognizable CSV header tokens separated by comma/tab/semicolon
    for (final delim in [',', '\t', ';']) {
      if (!firstLine.contains(delim)) continue;
      final headerCells = firstLine
          .split(delim)
          .map((c) => c.replaceAll('"', '').trim().toLowerCase())
          .toList();
      if (headerCells.length >= 2) {
        final knownCount = headerCells.where(_isKnownCsvHeaderToken).length;
        if (knownCount >= 2) return true;
      }
    }

    // Check strict multi-row uniform 2+ column CSV without TXT markers
    if (lines.length >= 2 && firstLine.contains(',')) {
      final txtMarkerLines = lines.where((l) {
        return RegExp(
          r'^(?:[A-F][\.\、\)]|(?:参考)?答案[：:]|解析[：:]|答[：:])',
          caseSensitive: false,
        ).hasMatch(l);
      }).length;
      if (txtMarkerLines > 0) return false;

      try {
        final rows = Csv(
          fieldDelimiter: ',',
          autoDetect: false,
          skipEmptyLines: true,
          skipEmptyLinesGreedy: true,
        ).decode(content);
        if (rows.length >= 2) {
          final colCount = rows.first.length;
          if (colCount >= 2 &&
              colCount <= 12 &&
              rows.every((r) => r.length == colCount)) {
            return true;
          }
        }
      } catch (_) {
        return false;
      }
    }

    return false;
  }

  static bool _isKnownCsvHeaderToken(String token) {
    const tokens = {
      '章节',
      '章',
      '单元',
      '分类',
      'chapter',
      'section',
      '题型',
      '类型',
      '题目类型',
      'type',
      '题干',
      '题目',
      '问题',
      '试题',
      '标题',
      'stem',
      'question',
      'title',
      '选项a',
      '选项b',
      '选项c',
      '选项d',
      'a',
      'b',
      'c',
      'd',
      'optiona',
      'optionb',
      '选项',
      'options',
      '答案',
      '参考答案',
      '标准答案',
      '正确答案',
      'answer',
      'correct',
      '解析',
      '答案解析',
      '说明',
      '详解',
      'explanation',
      'analysis',
    };
    return tokens.contains(token);
  }

  static String? _suggestTitleFromFileName(String? fileName) {
    if (fileName == null || fileName.trim().isEmpty) return null;
    var base = fileName.trim();
    final slashIdx = base.lastIndexOf(RegExp(r'[/\\]'));
    if (slashIdx >= 0) {
      base = base.substring(slashIdx + 1);
    }
    final dotIdx = base.lastIndexOf('.');
    if (dotIdx > 0) {
      base = base.substring(0, dotIdx);
    }
    return base.trim().isEmpty ? null : base.trim();
  }

  static String _stripMarkdownCodeFence(String raw) {
    final trimmed = raw.trim();
    final fenceMatch = RegExp(
      r'^```(?:json|csv|markdown|md|txt)?\s*\n([\s\S]*?)\n```$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (fenceMatch != null) {
      return fenceMatch.group(1)!.trim();
    }
    return trimmed;
  }

  // ---------------------------------------------------------------------------
  // 1. JSON Parser
  // ---------------------------------------------------------------------------

  static ImportParseResult parseJson(
    String rawJson, {
    String defaultDeckId = 'imported_deck',
  }) {
    final cleaned = _stripMarkdownCodeFence(_normalizeNewlines(rawJson));
    final dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (e) {
      return ImportParseResult(
        questions: const [],
        detectedFormat: ImportFormat.json,
        warnings: ['JSON 语法解析失败：$e'],
      );
    }

    String? title;
    String? category;
    String? subtitle;
    List<dynamic> rawList = const [];

    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      if (map['deck'] is Map) {
        final deckMap = Map<String, dynamic>.from(map['deck'] as Map);
        title = _nonEmptyStr(deckMap['title'] ?? deckMap['name']);
        category = _nonEmptyStr(deckMap['category']);
        subtitle = _nonEmptyStr(deckMap['subtitle'] ?? deckMap['description']);
        rawList = (deckMap['questions'] as List?) ?? const [];
      } else if (map['questions'] is List) {
        title = _nonEmptyStr(map['title'] ?? map['name']);
        category = _nonEmptyStr(map['category']);
        subtitle = _nonEmptyStr(map['subtitle'] ?? map['description']);
        rawList = map['questions'] as List;
      } else if (map['items'] is List || map['data'] is List) {
        title = _nonEmptyStr(map['title'] ?? map['name']);
        category = _nonEmptyStr(map['category']);
        rawList = (map['items'] ?? map['data']) as List;
      } else if (map.containsKey('stem') ||
          map.containsKey('question') ||
          map.containsKey('title')) {
        rawList = [map];
      }
    }

    final questions = <Question>[];
    final warnings = <String>[];

    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) {
        warnings.add('第 ${i + 1} 项不是有效的 JSON 对象，已跳过');
        continue;
      }
      final q = _questionFromFlexibleJson(
        Map<String, dynamic>.from(item),
        index: questions.length,
        defaultDeckId: defaultDeckId,
      );
      if (q != null) {
        questions.add(q);
      } else {
        warnings.add('第 ${i + 1} 项缺少有效题干，已跳过');
      }
    }

    return ImportParseResult(
      questions: questions,
      detectedFormat: ImportFormat.json,
      suggestedTitle: title,
      suggestedCategory: category,
      suggestedSubtitle: subtitle,
      warnings: warnings,
    );
  }

  static Question? _questionFromFlexibleJson(
    Map<String, dynamic> json, {
    required int index,
    required String defaultDeckId,
  }) {
    final stem = (json['stem'] ??
            json['question'] ??
            json['title'] ??
            json['prompt'] ??
            json['content'] ??
            '')
        .toString()
        .trim();
    if (stem.isEmpty) return null;

    final chapter =
        _nonEmptyStr(json['chapter'] ?? json['section']) ?? '默认章节';
    final rawTypeStr = _nonEmptyStr(
      json['type'] ?? json['questionType'] ?? json['qtype'] ?? json['kind'],
    );
    final explicitType =
        rawTypeStr != null ? QuestionType.fromString(rawTypeStr) : null;

    // Parse options from List<Map>, List<String>, Map<String, dynamic>, or optionA..F keys
    final options = <QuestionOption>[];
    final rawOptions = json['options'] ?? json['choices'];
    if (rawOptions is List) {
      const labels = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
      for (var i = 0; i < rawOptions.length; i++) {
        final opt = rawOptions[i];
        if (opt is Map) {
          final m = Map<String, dynamic>.from(opt);
          final label = _nonEmptyStr(m['label'] ?? m['key'] ?? m['id']) ??
              (i < labels.length ? labels[i] : '${i + 1}');
          final text =
              (m['text'] ?? m['content'] ?? m['value'] ?? '').toString().trim();
          if (text.isNotEmpty) {
            options.add(
              QuestionOption(label: label.toUpperCase(), text: text),
            );
          }
        } else if (opt != null) {
          final rawOptText = opt.toString().trim();
          if (rawOptText.isEmpty) continue;
          final prefixMatch = RegExp(
            r'^[\(\（]?([A-Ha-h])[\)\）\.\、:：]\s*(.+)$',
          ).firstMatch(rawOptText);
          if (prefixMatch != null) {
            options.add(
              QuestionOption(
                label: prefixMatch.group(1)!.toUpperCase(),
                text: prefixMatch.group(2)!.trim(),
              ),
            );
          } else {
            final fallbackLabel = i < labels.length ? labels[i] : '${i + 1}';
            options.add(QuestionOption(label: fallbackLabel, text: rawOptText));
          }
        }
      }
    } else if (rawOptions is Map) {
      for (final entry in rawOptions.entries) {
        final label = entry.key.toString().trim().toUpperCase();
        final text = (entry.value ?? '').toString().trim();
        if (label.isNotEmpty && text.isNotEmpty) {
          options.add(QuestionOption(label: label, text: text));
        }
      }
    } else {
      for (final label in ['A', 'B', 'C', 'D', 'E', 'F']) {
        final val = json['option$label'] ??
            json['option_${label.toLowerCase()}'] ??
            json[label];
        final text = (val ?? '').toString().trim();
        if (text.isNotEmpty) {
          options.add(QuestionOption(label: label, text: text));
        }
      }
    }

    // Parse correct labels / raw answer
    final rawCorrect =
        json['correctOptionLabels'] ??
        json['correct'] ??
        json['correctAnswer'] ??
        json['rightAnswer'];
    var rawAnswerText =
        (json['answerText'] ?? json['answer'] ?? json['referenceAnswer'] ?? '')
            .toString()
            .trim();

    final parsedCorrectLabels = <String>[];
    if (rawCorrect is List) {
      for (final item in rawCorrect) {
        final s = item.toString().trim();
        if (s.isNotEmpty) {
          parsedCorrectLabels.addAll(_extractOptionLettersOrTokens(s, options));
        }
      }
    } else if (rawCorrect != null && rawCorrect.toString().trim().isNotEmpty) {
      final s = rawCorrect.toString().trim();
      parsedCorrectLabels.addAll(_extractOptionLettersOrTokens(s, options));
      if (rawAnswerText.isEmpty) {
        rawAnswerText = s;
      }
    }

    // Parse answerPoints / points
    final rawPoints =
        json['answerPoints'] ?? json['points'] ?? json['keyPoints'];
    var answerPoints = <AnswerPoint>[];
    if (rawPoints is List) {
      for (var i = 0; i < rawPoints.length; i++) {
        final p = rawPoints[i];
        if (p is Map) {
          final m = Map<String, dynamic>.from(p);
          final pTitle = (m['title'] ?? m['heading'] ?? m['point'] ?? m['name'] ?? '')
              .toString()
              .trim();
          final pDetail =
              (m['detail'] ?? m['content'] ?? m['text'] ?? m['description'] ?? '')
                  .toString()
                  .trim();
          if (pTitle.isNotEmpty && pDetail.isNotEmpty) {
            answerPoints.add(AnswerPoint(title: pTitle, detail: pDetail));
          } else if (pDetail.isNotEmpty) {
            answerPoints.add(
              AnswerPoint(title: '要点 ${i + 1}', detail: pDetail),
            );
          }
        } else if (p != null) {
          final line = p.toString().trim();
          if (line.isEmpty) continue;
          final singlePts = extractAnswerPoints('$line\n占位：占位');
          if (singlePts.length == 2 && singlePts.first.title != '占位') {
            answerPoints.add(singlePts.first);
          } else {
            answerPoints.add(AnswerPoint(title: '要点 ${i + 1}', detail: line));
          }
        }
      }
    }

    final explanation =
        (json['explanation'] ?? json['analysis'] ?? json['hint'] ?? '')
            .toString()
            .trim();

    final baseNormalized = _buildNormalizedQuestion(
      id: _nonEmptyStr(json['id']) ?? '${defaultDeckId}_q_$index',
      deckId: _nonEmptyStr(json['deckId']) ?? defaultDeckId,
      chapter: chapter,
      orderIndex: (json['orderIndex'] is int)
          ? json['orderIndex'] as int
          : int.tryParse('${json['orderIndex'] ?? index}') ?? index,
      explicitType: explicitType,
      stem: stem,
      options: options,
      explicitCorrectLabels: parsedCorrectLabels,
      rawAnswerText: rawAnswerText,
      explicitAnswerPoints: answerPoints,
      explanation: explanation,
    );

    // Preserve study metadata when round-tripping full StudyDeck JSON backups
    final rawLastOpts = (json['lastUserOptions'] as List?) ?? const [];
    return baseNormalized.copyWith(
      userNote: (json['userNote'] ?? json['note'] ?? '').toString(),
      sourceUrl: (json['sourceUrl'] ?? json['url'] ?? '').toString(),
      isFavorite: json['isFavorite'] == true,
      mastery: json['mastery'] != null
          ? MasteryStatus.fromString(json['mastery'].toString())
          : MasteryStatus.unseen,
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

  // ---------------------------------------------------------------------------
  // 2. CSV Parser (based on package:csv ^9.0.0)
  // ---------------------------------------------------------------------------

  static ImportParseResult parseCsv(
    String rawCsv, {
    String defaultDeckId = 'imported_deck',
  }) {
    final cleaned = _normalizeNewlines(rawCsv).trim();
    if (cleaned.isEmpty) {
      return const ImportParseResult(
        questions: [],
        detectedFormat: ImportFormat.csv,
      );
    }

    final delimiter = _chooseCsvDelimiter(cleaned);
    final List<List<dynamic>> rows;
    try {
      rows = Csv(
        fieldDelimiter: delimiter,
        autoDetect: false,
        skipEmptyLines: true,
        skipEmptyLinesGreedy: true,
      ).decode(cleaned);
    } catch (e) {
      return ImportParseResult(
        questions: const [],
        detectedFormat: ImportFormat.csv,
        warnings: ['CSV 解析失败：$e'],
      );
    }

    if (rows.isEmpty) {
      return const ImportParseResult(
        questions: [],
        detectedFormat: ImportFormat.csv,
      );
    }

    final firstRow = rows.first.map((e) => e.toString().trim()).toList();
    final colMap = _detectCsvHeaderMapping(firstRow);
    final hasHeader = colMap != null;
    final startRow = hasHeader ? 1 : 0;

    final questions = <Question>[];
    final warnings = <String>[];

    for (var r = startRow; r < rows.length; r++) {
      final cells = rows[r].map((e) => e.toString().trim()).toList();
      if (cells.every((c) => c.isEmpty)) continue;

      final q = hasHeader
          ? _questionFromMappedCsvRow(
              cells,
              colMap,
              index: questions.length,
              defaultDeckId: defaultDeckId,
            )
          : _questionFromHeaderlessCsvRow(
              cells,
              index: questions.length,
              defaultDeckId: defaultDeckId,
            );

      if (q != null) {
        questions.add(q);
      } else {
        warnings.add('CSV 第 ${r + 1} 行缺少题干，已跳过');
      }
    }

    return ImportParseResult(
      questions: questions,
      detectedFormat: ImportFormat.csv,
      warnings: warnings,
    );
  }

  static String _chooseCsvDelimiter(String input) {
    final firstNewline = input.indexOf('\n');
    final firstLine =
        firstNewline >= 0 ? input.substring(0, firstNewline) : input;

    int countOutsideQuotes(String line, String delim) {
      var inQuotes = false;
      var count = 0;
      for (var i = 0; i < line.length; i++) {
        final ch = line[i];
        if (ch == '"') {
          inQuotes = !inQuotes;
        } else if (!inQuotes && ch == delim) {
          count++;
        }
      }
      return count;
    }

    final commaCount = countOutsideQuotes(firstLine, ',');
    final tabCount = countOutsideQuotes(firstLine, '\t');
    final semiCount = countOutsideQuotes(firstLine, ';');

    if (tabCount > commaCount && tabCount >= 1) return '\t';
    if (commaCount >= 1) return ',';
    if (semiCount >= 1) return ';';
    return ',';
  }

  static Map<String, int>? _detectCsvHeaderMapping(List<String> firstRow) {
    final map = <String, int>{};
    for (var i = 0; i < firstRow.length; i++) {
      final raw = firstRow[i]
          .replaceAll('\uFEFF', '')
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[\s_\-]+'), '');
      if (raw.isEmpty) continue;

      if ({'章节', '章', '单元', '模块', '分类', 'chapter', 'section'}.contains(raw)) {
        map.putIfAbsent('chapter', () => i);
      } else if ({'题型', '类型', '题目类型', 'type', 'qtype', 'kind'}.contains(raw)) {
        map.putIfAbsent('type', () => i);
      } else if ({
        '题干',
        '题目',
        '问题',
        '试题',
        '标题',
        '名词',
        'stem',
        'question',
        'title',
        'prompt',
      }.contains(raw)) {
        map.putIfAbsent('stem', () => i);
      } else if ({'选项a', 'a', 'a选项', '选项1', 'optiona', 'opta'}.contains(raw)) {
        map.putIfAbsent('optA', () => i);
      } else if ({'选项b', 'b', 'b选项', '选项2', 'optionb', 'optb'}.contains(raw)) {
        map.putIfAbsent('optB', () => i);
      } else if ({'选项c', 'c', 'c选项', '选项3', 'optionc', 'optc'}.contains(raw)) {
        map.putIfAbsent('optC', () => i);
      } else if ({'选项d', 'd', 'd选项', '选项4', 'optiond', 'optd'}.contains(raw)) {
        map.putIfAbsent('optD', () => i);
      } else if ({'选项e', 'e', 'e选项', '选项5', 'optione', 'opte'}.contains(raw)) {
        map.putIfAbsent('optE', () => i);
      } else if ({'选项f', 'f', 'f选项', '选项6', 'optionf', 'optf'}.contains(raw)) {
        map.putIfAbsent('optF', () => i);
      } else if ({'选项', '候选项', 'options', 'choices'}.contains(raw)) {
        map.putIfAbsent('options', () => i);
      } else if ({
        '答案',
        '参考答案',
        '标准答案',
        '正确答案',
        'answer',
        'correct',
        'rightanswer',
      }.contains(raw)) {
        map.putIfAbsent('answer', () => i);
      } else if ({
        '解析',
        '答案解析',
        '详解',
        '说明',
        '提示',
        '备注',
        'explanation',
        'analysis',
      }.contains(raw)) {
        map.putIfAbsent('explanation', () => i);
      }
    }

    if (map.containsKey('stem') ||
        (map.containsKey('answer') && firstRow.length >= 2)) {
      if (!map.containsKey('stem')) {
        // Pick first unmapped column as stem
        for (var i = 0; i < firstRow.length; i++) {
          if (!map.values.contains(i)) {
            map['stem'] = i;
            break;
          }
        }
      }
      return map;
    }
    return null;
  }

  static Question? _questionFromMappedCsvRow(
    List<String> cells,
    Map<String, int> colMap, {
    required int index,
    required String defaultDeckId,
  }) {
    String cell(String key) {
      final idx = colMap[key];
      if (idx == null || idx < 0 || idx >= cells.length) return '';
      return cells[idx].trim();
    }

    final stem = cell('stem');
    if (stem.isEmpty) return null;

    final chapter = cell('chapter').isEmpty ? '默认章节' : cell('chapter');
    final rawType = cell('type');
    final explicitType =
        rawType.isNotEmpty ? QuestionType.fromString(rawType) : null;

    final options = <QuestionOption>[];
    for (final label in ['A', 'B', 'C', 'D', 'E', 'F']) {
      final optText = cell('opt$label');
      if (optText.isNotEmpty) {
        options.add(
          QuestionOption(
            label: label,
            text: _stripLeadingOptionLabel(optText, label),
          ),
        );
      }
    }

    if (options.isEmpty && cell('options').isNotEmpty) {
      options.addAll(_parseCombinedOptionsText(cell('options')));
    }

    final answer = cell('answer');
    final explanation = cell('explanation');

    return _buildNormalizedQuestion(
      id: '${defaultDeckId}_q_$index',
      deckId: defaultDeckId,
      chapter: chapter,
      orderIndex: index,
      explicitType: explicitType,
      stem: stem,
      options: options,
      explicitCorrectLabels: const [],
      rawAnswerText: answer,
      explicitAnswerPoints: const [],
      explanation: explanation,
    );
  }

  static Question? _questionFromHeaderlessCsvRow(
    List<String> cells, {
    required int index,
    required String defaultDeckId,
  }) {
    if (cells.isEmpty) return null;
    if (cells.length == 1) {
      final stem = cells[0];
      if (stem.isEmpty) return null;
      return Question(
        id: '${defaultDeckId}_q_$index',
        deckId: defaultDeckId,
        orderIndex: index,
        stem: stem,
      );
    }
    if (cells.length == 2) {
      if (cells[0].isEmpty) return null;
      return _buildNormalizedQuestion(
        id: '${defaultDeckId}_q_$index',
        deckId: defaultDeckId,
        chapter: '默认章节',
        orderIndex: index,
        explicitType: null,
        stem: cells[0],
        options: const [],
        explicitCorrectLabels: const [],
        rawAnswerText: cells[1],
        explicitAnswerPoints: const [],
        explanation: '',
      );
    }
    if (cells.length == 3) {
      if (cells[1].isEmpty) return null;
      final isFirstType = RegExp(
        r'^(?:单选|多选|判断|填空|简答|思考|名词)',
      ).hasMatch(cells[0]);
      return _buildNormalizedQuestion(
        id: '${defaultDeckId}_q_$index',
        deckId: defaultDeckId,
        chapter: isFirstType ? '默认章节' : (cells[0].isEmpty ? '默认章节' : cells[0]),
        orderIndex: index,
        explicitType: isFirstType ? QuestionType.fromString(cells[0]) : null,
        stem: cells[1],
        options: const [],
        explicitCorrectLabels: const [],
        rawAnswerText: cells[2],
        explicitAnswerPoints: const [],
        explanation: '',
      );
    }

    // 8 or 9+ column standard layout: [章节, 题型, 题干, A, B, C, D, 答案, (解析)]
    if (cells.length >= 8) {
      final stem = cells[2];
      if (stem.isEmpty) return null;
      final options = <QuestionOption>[];
      const labels = ['A', 'B', 'C', 'D'];
      for (var i = 0; i < 4; i++) {
        if (cells[3 + i].isNotEmpty) {
          options.add(
            QuestionOption(
              label: labels[i],
              text: _stripLeadingOptionLabel(cells[3 + i], labels[i]),
            ),
          );
        }
      }
      return _buildNormalizedQuestion(
        id: '${defaultDeckId}_q_$index',
        deckId: defaultDeckId,
        chapter: cells[0].isEmpty ? '默认章节' : cells[0],
        orderIndex: index,
        explicitType:
            cells[1].isNotEmpty ? QuestionType.fromString(cells[1]) : null,
        stem: stem,
        options: options,
        explicitCorrectLabels: const [],
        rawAnswerText: cells[7],
        explicitAnswerPoints: const [],
        explanation: cells.length >= 9 ? cells[8] : '',
      );
    }

    // Fallback: [题干, ...中间选项..., 答案]
    final stem = cells.first;
    if (stem.isEmpty) return null;
    final answer = cells.last;
    final options = <QuestionOption>[];
    const labels = ['A', 'B', 'C', 'D', 'E', 'F'];
    for (var i = 1; i < cells.length - 1 && i - 1 < labels.length; i++) {
      if (cells[i].isNotEmpty) {
        options.add(QuestionOption(label: labels[i - 1], text: cells[i]));
      }
    }
    return _buildNormalizedQuestion(
      id: '${defaultDeckId}_q_$index',
      deckId: defaultDeckId,
      chapter: '默认章节',
      orderIndex: index,
      explicitType: null,
      stem: stem,
      options: options,
      explicitCorrectLabels: const [],
      rawAnswerText: answer,
      explicitAnswerPoints: const [],
      explanation: '',
    );
  }

  static String _stripLeadingOptionLabel(String text, String label) {
    final m = RegExp(
      '^\\s*[\\(\\（]?$label[\\)\\）\\.\\、:：]\\s*(.+)\$',
      caseSensitive: false,
    ).firstMatch(text);
    return m != null ? m.group(1)!.trim() : text.trim();
  }

  static List<QuestionOption> _parseCombinedOptionsText(String raw) {
    final lines = raw
        .split(RegExp(r'[\n|]'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final result = <QuestionOption>[];
    const labels = ['A', 'B', 'C', 'D', 'E', 'F'];
    for (var i = 0; i < lines.length; i++) {
      final parsed = _tryParseOptionLine(lines[i]);
      if (parsed.isNotEmpty) {
        result.addAll(parsed);
      } else if (i < labels.length) {
        result.add(QuestionOption(label: labels[i], text: lines[i]));
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // 3. TXT / Markdown Smart Rule Parser
  // ---------------------------------------------------------------------------

  static final RegExp _chapterPattern = RegExp(
    r'^(?:#{1,4}\s*)?\*{0,2}(第\s*[0-9一二三四五六七八九十百零]+\s*[章节篇单元讲部分课](?:[\s：:、.\-—]+.*)?)\*{0,2}$',
  );

  static final RegExp _mdHeadingPattern = RegExp(r'^(#{1,3})\s+(.+)$');

  static final RegExp _metaBlockquotePattern = RegExp(
    r'^>\s*(分类|简介|副标题|说明)\s*[：:]\s*(.+)$',
  );

  static final RegExp _horizontalRulePattern = RegExp(r'^(?:\-{3,}|\*{3,}|_{3,})$');

  static final RegExp _answerHeaderPattern = RegExp(
    r'^(?:\*{0,2})(?:【(?:参考|标准|正确)?答案】|\[(?:参考|标准|正确)?答案\]|(?:参考|标准|正确)?答案|答|Answer)(?:\*{0,2})\s*[：:]?\s*(.*)$',
    caseSensitive: false,
  );

  static final RegExp _explanationHeaderPattern = RegExp(
    r'^(?:\*{0,2})(?:【(?:答案)?解析】|\[(?:答案)?解析\]|(?:答案)?解析|详解|说明|提示|记忆口诀|Explanation)(?:\*{0,2})\s*[：:]\s*(.*)$',
    caseSensitive: false,
  );

  static const String _typeKeywordGroup =
      r'单选题|多选题|判断题|是非题|填空题|简答题|问答题|论述题|思考题|名词解释|单选|多选|判断|填空|简答|思考';

  static ImportParseResult parseTxtOrMarkdown(
    String rawText, {
    String defaultDeckId = 'imported_deck',
  }) {
    final cleaned = _normalizeNewlines(rawText);
    final lines = cleaned.split('\n');

    String? suggestedTitle;
    String? suggestedCategory;
    String? suggestedSubtitle;

    var currentChapter = '默认章节';
    var h1WasProvisionalChapter = false;

    final drafts = <_DraftQuestion>[];
    _DraftQuestion? current;
    var section = _ParseSection.stem;
    var prevLineWasBlank = true;

    void flushCurrent() {
      if (current != null && current!.hasContent) {
        drafts.add(current!);
      }
      current = null;
      section = _ParseSection.stem;
    }

    for (var i = 0; i < lines.length; i++) {
      final rawLine = lines[i];
      final trimmed = rawLine.trim();

      if (trimmed.isEmpty) {
        if (current != null) {
          if (section == _ParseSection.answer &&
              current!.answerLines.isNotEmpty &&
              current!.answerLines.last.isNotEmpty) {
            current!.answerLines.add('');
          } else if (section == _ParseSection.explanation &&
              current!.explanationLines.isNotEmpty &&
              current!.explanationLines.last.isNotEmpty) {
            current!.explanationLines.add('');
          }
        }
        prevLineWasBlank = true;
        continue;
      }

      // 0. Metadata blockquote at top of exported Markdown (> 分类：... / > 简介：...)
      if (current == null && drafts.isEmpty) {
        final metaMatch = _metaBlockquotePattern.firstMatch(trimmed);
        if (metaMatch != null) {
          final key = metaMatch.group(1)!;
          final val = metaMatch.group(2)!.trim();
          if (key == '分类') {
            suggestedCategory = val;
          } else {
            suggestedSubtitle = val;
          }
          prevLineWasBlank = false;
          continue;
        }
      }

      // 1. Horizontal rule separator (`---`)
      if (_horizontalRulePattern.hasMatch(trimmed)) {
        flushCurrent();
        prevLineWasBlank = true;
        continue;
      }

      // 2. Explicit Chapter Line (`第1章 xxx`, `## 第二章 xxx`)
      final chapterMatch = _chapterPattern.firstMatch(trimmed);
      if (chapterMatch != null) {
        flushCurrent();
        currentChapter = chapterMatch.group(1)!.replaceAll('**', '').trim();
        h1WasProvisionalChapter = false;
        prevLineWasBlank = true;
        continue;
      }

      // 3. Markdown Heading (`# xxx`, `## xxx`, `### xxx`) that isn't a question line
      final mdHeadingMatch = _mdHeadingPattern.firstMatch(trimmed);
      if (mdHeadingMatch != null) {
        final hashes = mdHeadingMatch.group(1)!;
        final headingBody = mdHeadingMatch.group(2)!.replaceAll('**', '').trim();
        final parsedAsQ = _tryParseQuestionStart(headingBody);
        final hasQuestionCues = parsedAsQ != null &&
            (parsedAsQ.explicitType != null ||
                headingBody.startsWith(RegExp(r'^(?:Q\d*[:：\.]|问[题]?[：:])')));
        if (!hasQuestionCues) {
          flushCurrent();
          if (hashes == '#' &&
              suggestedTitle == null &&
              drafts.isEmpty &&
              currentChapter == '默认章节') {
            suggestedTitle = headingBody;
            currentChapter = headingBody;
            h1WasProvisionalChapter = true;
          } else {
            if (h1WasProvisionalChapter && drafts.isEmpty) {
              // H1 was deck title, H2/H3 is the actual first chapter
              h1WasProvisionalChapter = false;
            }
            currentChapter = headingBody;
          }
          prevLineWasBlank = true;
          continue;
        }
      }

      // 4. Answer / Explanation section headers (checked BEFORE generic lines)
      if (current != null) {
        final expMatch = _explanationHeaderPattern.firstMatch(trimmed);
        if (expMatch != null) {
          section = _ParseSection.explanation;
          final rest = expMatch.group(1)!.trim();
          if (rest.isNotEmpty) {
            current!.explanationLines.add(rest);
          }
          prevLineWasBlank = false;
          continue;
        }

        final ansMatch = _answerHeaderPattern.firstMatch(trimmed);
        if (ansMatch != null && !_isFalsePositiveAnswerA(trimmed, current!)) {
          section = _ParseSection.answer;
          final rest = ansMatch.group(1)!.trim();
          if (rest.isNotEmpty) {
            current!.answerLines.add(rest);
          }
          prevLineWasBlank = false;
          continue;
        }
      }

      // 5. Option lines (`A. xxx`, `(A) xxx`, or multi-option line `A. xx  B. yy`)
      if (current != null &&
          (section == _ParseSection.stem || section == _ParseSection.options)) {
        final parsedOpts = _tryParseOptionLine(trimmed);
        if (parsedOpts.isNotEmpty) {
          section = _ParseSection.options;
          current!.options.addAll(parsedOpts);
          prevLineWasBlank = false;
          continue;
        }
      }

      // 6. New Question Start Line detection (with lookahead protection for numbered answer points!)
      final qStart = _tryParseQuestionStart(trimmed);
      if (qStart != null) {
        final shouldStartNew = current == null ||
            _shouldBreakIntoNewQuestion(
              lines: lines,
              lineIndex: i,
              candidate: qStart,
              currentSection: section,
              prevLineWasBlank: prevLineWasBlank,
            );
        if (shouldStartNew) {
          flushCurrent();
          if (h1WasProvisionalChapter && suggestedTitle != null) {
            // Keep H1 as chapter too if no H2 chapter appeared
            h1WasProvisionalChapter = false;
          }
          final draft = _DraftQuestion(
            chapter: currentChapter,
            explicitType: qStart.explicitType,
          );
          final cleanedStem = _extractInlineParenAnswer(qStart.stem, draft);
          if (cleanedStem.isNotEmpty) {
            draft.stemLines.add(cleanedStem);
          }
          current = draft;
          section = _ParseSection.stem;
          prevLineWasBlank = false;
          continue;
        }
      }

      // 7. Unnumbered question after a blank line when current question already finished answer/explanation
      if (current != null &&
          prevLineWasBlank &&
          (section == _ParseSection.answer ||
              section == _ParseSection.explanation) &&
          _looksLikeStandaloneUnnumberedQuestion(lines, i)) {
        flushCurrent();
        final draft = _DraftQuestion(chapter: currentChapter);
        final cleanedStem = _extractInlineParenAnswer(trimmed, draft);
        draft.stemLines.add(cleanedStem);
        current = draft;
        section = _ParseSection.stem;
        prevLineWasBlank = false;
        continue;
      }

      // 8. Append line to active section (or start first unnumbered question)
      if (current == null) {
        final draft = _DraftQuestion(chapter: currentChapter);
        final cleanedStem = _extractInlineParenAnswer(trimmed, draft);
        draft.stemLines.add(cleanedStem);
        current = draft;
        section = _ParseSection.stem;
      } else {
        switch (section) {
          case _ParseSection.stem:
            final cleanedStem = _extractInlineParenAnswer(trimmed, current!);
            current!.stemLines.add(cleanedStem);
          case _ParseSection.options:
            if (current!.options.isNotEmpty) {
              final last = current!.options.removeLast();
              current!.options.add(
                QuestionOption(
                  label: last.label,
                  text: '${last.text}\n$trimmed',
                ),
              );
            }
          case _ParseSection.answer:
            current!.answerLines.add(trimmed);
          case _ParseSection.explanation:
            current!.explanationLines.add(trimmed);
        }
      }
      prevLineWasBlank = false;
    }

    flushCurrent();

    final questions = <Question>[];
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      final stem = d.stemLines.join('\n').trim();
      if (stem.isEmpty) continue;

      var rawAnswer = d.answerLines.join('\n').trim();
      if (rawAnswer.isEmpty && d.inlineParenAnswer != null) {
        rawAnswer = d.inlineParenAnswer!;
      }
      final explanation = d.explanationLines.join('\n').trim();

      questions.add(
        _buildNormalizedQuestion(
          id: '${defaultDeckId}_q_${questions.length}',
          deckId: defaultDeckId,
          chapter: d.chapter,
          orderIndex: questions.length,
          explicitType: d.explicitType,
          stem: stem,
          options: d.options,
          explicitCorrectLabels: const [],
          rawAnswerText: rawAnswer,
          explicitAnswerPoints: const [],
          explanation: explanation,
        ),
      );
    }

    return ImportParseResult(
      questions: questions,
      detectedFormat: ImportFormat.txtOrMarkdown,
      suggestedTitle: suggestedTitle,
      suggestedCategory: suggestedCategory,
      suggestedSubtitle: suggestedSubtitle,
    );
  }

  static bool _isFalsePositiveAnswerA(String line, _DraftQuestion current) {
    // Prevent "A: 选项内容" from matching Answer header when no options exist yet
    if (RegExp(r'^A\s*[：:]', caseSensitive: false).hasMatch(line) &&
        !RegExp(r'^Answer\s*[：:]', caseSensitive: false).hasMatch(line)) {
      if (current.options.isEmpty) return true;
    }
    return false;
  }

  static ({QuestionType? explicitType, String stem, bool hasExplicitMarker})?
      _tryParseQuestionStart(String rawLine) {
    var line = rawLine.trim();
    if (line.startsWith('### ') || line.startsWith('#### ')) {
      line = line.replaceFirst(RegExp(r'^#{3,4}\s+'), '').trim();
    }

    // Pattern 1: Leading type badge, optional number: `【单选题】1. xxx` or `[思考题] xxx` or `（多选题）2、xxx`
    final p1 = RegExp(
      '^[\\(\\[【（]\\s*($_typeKeywordGroup)\\s*[\\)\\]】）]\\s*(?:\\d+[\\.\\、\\)\\s]\\s*)?(.+)\$',
    ).firstMatch(line);
    if (p1 != null) {
      return (
        explicitType: QuestionType.fromString(p1.group(1)!),
        stem: p1.group(2)!.trim(),
        hasExplicitMarker: true,
      );
    }

    // Pattern 2: Number + type badge: `1. [思考题] xxx`, `18、【单选题】xxx`, `(1) （判断题）xxx`
    final p2 = RegExp(
      '^(?:\\(?\\d+\\)?[\\.\\、\\)\\s]|Q\\d*[:：\\.\\s])\\s*[\\(\\[【（]\\s*($_typeKeywordGroup)\\s*[\\)\\]】）]\\s*(.+)\$',
      caseSensitive: false,
    ).firstMatch(line);
    if (p2 != null) {
      return (
        explicitType: QuestionType.fromString(p2.group(1)!),
        stem: p2.group(2)!.trim(),
        hasExplicitMarker: true,
      );
    }

    // Pattern 3: Q: / Q1: / 问： / 问题： / 题目：
    final p3 = RegExp(
      r'^(?:Q\d*|问题|题目|题干|问)\s*[：:\.]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (p3 != null) {
      final inner = p3.group(1)!.trim();
      final nested = _tryParseQuestionStart(inner);
      if (nested != null && nested.explicitType != null) {
        return (
          explicitType: nested.explicitType,
          stem: nested.stem,
          hasExplicitMarker: true,
        );
      }
      return (explicitType: null, stem: inner, hasExplicitMarker: true);
    }

    // Pattern 4: Numbered line `1. xxx`, `18、xxx`, `2) xxx`
    final p4 = RegExp(r'^(\d+)[\.\、\)]\s*(.+)$').firstMatch(line);
    if (p4 != null) {
      var body = p4.group(2)!.trim();
      QuestionType? trailingType;
      final suffixType = RegExp(
        '^(.*?)[\\(\\[【（]\\s*($_typeKeywordGroup)\\s*[\\)\\]】）]\\s*\$',
      ).firstMatch(body);
      if (suffixType != null && suffixType.group(1)!.trim().isNotEmpty) {
        body = suffixType.group(1)!.trim();
        trailingType = QuestionType.fromString(suffixType.group(2)!);
      }
      return (
        explicitType: trailingType,
        stem: body,
        hasExplicitMarker: trailingType != null,
      );
    }

    return null;
  }

  /// Determines whether a numbered line encountered inside an existing question
  /// starts a new question or is merely a numbered sub-point inside an answer.
  static bool _shouldBreakIntoNewQuestion({
    required List<String> lines,
    required int lineIndex,
    required ({QuestionType? explicitType, String stem, bool hasExplicitMarker})
        candidate,
    required _ParseSection currentSection,
    required bool prevLineWasBlank,
  }) {
    if (candidate.hasExplicitMarker || candidate.explicitType != null) {
      return true;
    }

    // Look ahead until the next chapter, blank-separated numbered line, or EOF
    // to see if this candidate owns options (`A.`) or its own `答案：` block!
    var sawOption = false;
    var sawAnswerMarker = false;
    var lookaheadBlank = false;

    for (var j = lineIndex + 1; j < lines.length && j <= lineIndex + 18; j++) {
      final t = lines[j].trim();
      if (t.isEmpty) {
        lookaheadBlank = true;
        continue;
      }
      if (_chapterPattern.hasMatch(t) ||
          _mdHeadingPattern.hasMatch(t) ||
          _horizontalRulePattern.hasMatch(t)) {
        break;
      }
      if (_tryParseOptionLine(t).isNotEmpty) {
        sawOption = true;
        break;
      }
      if (_answerHeaderPattern.hasMatch(t)) {
        sawAnswerMarker = true;
        break;
      }
      final nextQ = _tryParseQuestionStart(t);
      if (nextQ != null) {
        if (nextQ.hasExplicitMarker || lookaheadBlank) {
          break;
        }
        // Another consecutive numbered line (`2. ...`) came immediately with no
        // options and no `答案：` in between -> they are sibling list items!
        if (currentSection == _ParseSection.answer ||
            currentSection == _ParseSection.explanation) {
          break;
        }
      }
      lookaheadBlank = false;
    }

    if (sawOption || sawAnswerMarker) {
      return true;
    }

    if (currentSection == _ParseSection.answer ||
        currentSection == _ParseSection.explanation) {
      // Inside an answer/explanation block with no own `答案：` or `A.` options:
      // only break if separated by a blank line AND phrased like a question.
      if (prevLineWasBlank &&
          (candidate.stem.endsWith('？') ||
              candidate.stem.endsWith('?') ||
              candidate.stem.contains('____'))) {
        return true;
      }
      return false;
    }

    // While in options section, a numbered line `2. ...` starts the next question
    if (currentSection == _ParseSection.options) {
      return true;
    }

    return prevLineWasBlank;
  }

  static bool _looksLikeStandaloneUnnumberedQuestion(
    List<String> lines,
    int index,
  ) {
    final line = lines[index].trim();
    if (_tryParseOptionLine(line).isNotEmpty) return false;
    if (_answerHeaderPattern.hasMatch(line) ||
        _explanationHeaderPattern.hasMatch(line)) {
      return false;
    }
    // Check if within the next 8 lines (before a blank line) there are options or an answer header
    for (var j = index + 1; j < lines.length && j <= index + 8; j++) {
      final t = lines[j].trim();
      if (t.isEmpty) break;
      if (_tryParseOptionLine(t).isNotEmpty ||
          _answerHeaderPattern.hasMatch(t)) {
        return true;
      }
    }
    return false;
  }

  static List<QuestionOption> _tryParseOptionLine(String trimmed) {
    var line = trimmed;
    if (line.startsWith('- ') || line.startsWith('* ')) {
      final afterBullet = line.substring(2).trim();
      if (RegExp(r'^[\(\（]?[A-Fa-f][\)\）\.\、]').hasMatch(afterBullet)) {
        line = afterBullet;
      } else {
        return const [];
      }
    }

    final firstMatch = RegExp(
      r'^[\(\（]?([A-Fa-f])[\)\）\.\、:：]\s*(.+)$',
    ).firstMatch(line);
    if (firstMatch == null) return const [];

    // Do not confuse "A: Answer text" if label isn't standard option style and line starts with Answer:
    if (RegExp(r'^Answer\s*[：:]', caseSensitive: false).hasMatch(line)) {
      return const [];
    }

    // Support multiple options on a single line: `A. 8小时   B. 72小时   C. 168小时   D. 720小时`
    final multiSplitter = RegExp(
      r'(?:^|\s{2,}|\t+)[\(\（]?([A-Fa-f])[\)\）\.\、:：]\s*',
    );
    final matches = multiSplitter.allMatches(line).toList();
    if (matches.length >= 2) {
      final opts = <QuestionOption>[];
      for (var i = 0; i < matches.length; i++) {
        final label = matches[i].group(1)!.toUpperCase();
        final start = matches[i].end;
        final end =
            (i + 1 < matches.length) ? matches[i + 1].start : line.length;
        final text = line.substring(start, end).trim();
        if (text.isNotEmpty) {
          opts.add(QuestionOption(label: label, text: text));
        }
      }
      if (opts.length >= 2) return opts;
    }

    return [
      QuestionOption(
        label: firstMatch.group(1)!.toUpperCase(),
        text: firstMatch.group(2)!.trim(),
      ),
    ];
  }

  static String _extractInlineParenAnswer(String stemLine, _DraftQuestion draft) {
    final parenMatch = RegExp(
      r'[\(\（]\s*([A-Fa-f]{1,6}|对|错|正确|错误|√|×)\s*[\)\）]',
    ).firstMatch(stemLine);
    if (parenMatch != null) {
      draft.inlineParenAnswer ??= parenMatch.group(1)!.trim();
      return stemLine.replaceRange(parenMatch.start, parenMatch.end, '（  ）');
    }
    return stemLine;
  }

  // ---------------------------------------------------------------------------
  // Shared Question Normalization, Type Inference & AnswerPoint Extraction
  // ---------------------------------------------------------------------------

  static Question _buildNormalizedQuestion({
    required String id,
    required String deckId,
    required String chapter,
    required int orderIndex,
    required QuestionType? explicitType,
    required String stem,
    required List<QuestionOption> options,
    required List<String> explicitCorrectLabels,
    required String rawAnswerText,
    required List<AnswerPoint> explicitAnswerPoints,
    required String explanation,
  }) {
    final cleanChapter = chapter.trim().isEmpty ? '默认章节' : chapter.trim();
    final cleanAnswerRaw = rawAnswerText
        .replaceFirst(
          RegExp(r'^(?:正确答案|标准答案|参考答案|答案)\s*[：:]\s*'),
          '',
        )
        .trim();

    final tfVerdict = _parseTrueFalseVerdict(cleanAnswerRaw);
    final hasTrueFalseOptions = options.length == 2 &&
        _parseTrueFalseVerdict(options[0].text) != null &&
        _parseTrueFalseVerdict(options[1].text) != null;

    // 1. Determine QuestionType
    QuestionType resolvedType;
    if (explicitType != null) {
      resolvedType = explicitType;
    } else if ((options.isEmpty && tfVerdict != null) || hasTrueFalseOptions) {
      resolvedType = QuestionType.trueFalse;
    } else if (options.isNotEmpty) {
      final candidateLabels = explicitCorrectLabels.isNotEmpty
          ? explicitCorrectLabels
          : _extractOptionLettersOrTokens(cleanAnswerRaw, options);
      resolvedType = candidateLabels.length > 1
          ? QuestionType.multipleChoice
          : QuestionType.singleChoice;
    } else if (stem.contains('____') &&
        cleanAnswerRaw.isNotEmpty &&
        !cleanAnswerRaw.contains('\n') &&
        cleanAnswerRaw.length <= 24) {
      resolvedType = QuestionType.fillBlank;
    } else if (RegExp(r'^(?:简述|试述|论述|列举|说明)').hasMatch(stem)) {
      resolvedType = QuestionType.shortAnswer;
    } else {
      resolvedType = QuestionType.thinking;
    }

    // 2. Normalize Options & Correct Labels for Objective Questions
    var normalizedOptions = List<QuestionOption>.from(options);
    var correctLabels = <String>[];

    if (resolvedType == QuestionType.trueFalse) {
      if (normalizedOptions.isEmpty) {
        normalizedOptions = const [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ];
      }
      if (explicitCorrectLabels.isNotEmpty) {
        final first = explicitCorrectLabels.first.toUpperCase();
        final v = _parseTrueFalseVerdict(first);
        if (v != null) {
          correctLabels = [_findTrueFalseOptionLabel(normalizedOptions, v)];
        } else if (normalizedOptions.any((o) => o.label == first)) {
          correctLabels = [first];
        }
      }
      if (correctLabels.isEmpty && tfVerdict != null) {
        correctLabels = [
          _findTrueFalseOptionLabel(normalizedOptions, tfVerdict),
        ];
      }
      if (correctLabels.isEmpty) {
        correctLabels =
            _extractOptionLettersOrTokens(cleanAnswerRaw, normalizedOptions);
      }

      final displayTf = correctLabels.isEmpty
          ? cleanAnswerRaw
          : _formatTrueFalseAnswerText(normalizedOptions, correctLabels.first);
      return Question(
        id: id,
        deckId: deckId,
        chapter: cleanChapter,
        orderIndex: orderIndex,
        type: resolvedType,
        stem: stem,
        options: normalizedOptions,
        correctOptionLabels: correctLabels,
        answerText: displayTf,
        explanation: explanation,
      );
    }

    if (resolvedType.isObjective) {
      correctLabels = explicitCorrectLabels.isNotEmpty
          ? _dedupeUpperLabels(explicitCorrectLabels)
          : _extractOptionLettersOrTokens(cleanAnswerRaw, normalizedOptions);

      // Upgrade singleChoice -> multipleChoice if explicitType wasn't forced or even if multiple correct options exist
      if (explicitType == null && correctLabels.length > 1) {
        resolvedType = QuestionType.multipleChoice;
      }

      final answerSummary = correctLabels.isNotEmpty
          ? '正确答案：${correctLabels.join('、')}'
          : rawAnswerText.trim();

      return Question(
        id: id,
        deckId: deckId,
        chapter: cleanChapter,
        orderIndex: orderIndex,
        type: resolvedType,
        stem: stem,
        options: normalizedOptions,
        correctOptionLabels: correctLabels,
        answerText: answerSummary,
        explanation: explanation,
      );
    }

    // 3. Subjective Question: Extract Structured AnswerPoints!
    var points = List<AnswerPoint>.from(explicitAnswerPoints);
    if (points.isEmpty && cleanAnswerRaw.isNotEmpty) {
      points = extractAnswerPoints(cleanAnswerRaw);
    }

    var formattedAnswerText = cleanAnswerRaw;
    if (formattedAnswerText.isEmpty && points.isNotEmpty) {
      formattedAnswerText =
          points.map((p) => '${p.title}\n${p.detail}').join('\n\n');
    }

    return Question(
      id: id,
      deckId: deckId,
      chapter: cleanChapter,
      orderIndex: orderIndex,
      type: resolvedType,
      stem: stem,
      options: normalizedOptions,
      correctOptionLabels: const [],
      answerText: formattedAnswerText,
      answerPoints: points,
      explanation: explanation,
    );
  }

  /// Extracts structured [AnswerPoint] cards from formatted subjective answers:
  /// - Supports `Question.parsePointsFromText` (multi-block headings & colon lines)
  /// - Supports semicolon-separated points (`1. 诱因多：...；2. 发展快：...`)
  /// - Supports bulleted/numbered colon points preceded by an intro line
  /// - Supports numbered multi-point paragraphs without colons
  static List<AnswerPoint> extractAnswerPoints(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    // 1. Delegate first to shared Question.parsePointsFromText
    final direct = Question.parsePointsFromText(trimmed);
    if (direct.isNotEmpty) return direct;

    // 2. Semicolon-separated inline points (common in CSV cells)
    if (trimmed.contains('；') || trimmed.contains(';')) {
      final semiParts = trimmed
          .split(RegExp(r'[；;]\s*(?=\n|\d+[\.\、\)]|[①②③④⑤⑥⑦⑧⑨⑩]|\([0-9一二三四五六]+\)|[^\n；;]{2,16}[：:])'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (semiParts.length >= 2) {
        final rejoined = semiParts.join('\n');
        final fromSemi = Question.parsePointsFromText(rejoined);
        if (fromSemi.isNotEmpty) return fromSemi;
      }
    }

    // 3. Multi-line colon points where an introductory line (e.g. "主要包括以下三点：") exists
    final lines = trimmed
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final colonRegex = RegExp(
      r'^(?:[\d]+[\.\、\)]|\([0-9一二三四五六七八九十]+\)|[①②③④⑤⑥⑦⑧⑨⑩]|[一二三四五六七八九十]+、|[\-\*•])?\s*\*{0,2}([^：:\n]{2,24})\*{0,2}\s*[：:]\s*(.+)$',
    );

    final extractedColonPoints = <AnswerPoint>[];
    var nonMatchingSubstantiveLines = 0;

    for (final line in lines) {
      final m = colonRegex.firstMatch(line);
      if (m != null) {
        final cleanTitle = m
            .group(1)!
            .replaceAll('**', '')
            .replaceAll(RegExp(r'^[\-\*•\s]+'), '')
            .trim();
        final detail = m.group(2)!.trim();
        if (cleanTitle.isNotEmpty && detail.isNotEmpty) {
          extractedColonPoints.add(
            AnswerPoint(title: cleanTitle, detail: detail),
          );
          continue;
        }
      }
      // Allow a short intro line ending in `：` like `主要有以下几个方面：`
      if (line.endsWith('：') || line.endsWith(':')) {
        continue;
      }
      // Append continuation line to previous point if indented/plain
      if (extractedColonPoints.isNotEmpty &&
          !RegExp(r'^(?:\d+[\.\、\)]|[①②③④⑤⑥]|[\-\*•])').hasMatch(line)) {
        final prev = extractedColonPoints.removeLast();
        extractedColonPoints.add(
          AnswerPoint(title: prev.title, detail: '${prev.detail}\n$line'),
        );
      } else {
        nonMatchingSubstantiveLines++;
      }
    }

    if (extractedColonPoints.length >= 2 && nonMatchingSubstantiveLines == 0) {
      return extractedColonPoints;
    }

    // 4. Numbered points without colons: `1. xxx\n2. yyy\n3. zzz`
    final numberedRegex = RegExp(
      r'^(?:(\d+)[\.\、\)]|\(([0-9一二三四五六七八九十]+)\)|([①②③④⑤⑥⑦⑧⑨⑩]))\s*(.+)$',
    );
    final numberedPoints = <AnswerPoint>[];
    for (final line in lines) {
      final m = numberedRegex.firstMatch(line);
      if (m != null) {
        final body = m.group(4)!.replaceAll('**', '').trim();
        if (body.isNotEmpty) {
          numberedPoints.add(
            AnswerPoint(
              title: '要点 ${numberedPoints.length + 1}',
              detail: body,
            ),
          );
        }
      }
    }
    if (numberedPoints.length >= 2 &&
        numberedPoints.length >= lines.length - 1) {
      return numberedPoints;
    }

    return const [];
  }

  static bool? _parseTrueFalseVerdict(String raw) {
    final s = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^[\(\（\[\【]|[\)\）\]\】。\.]$'), '')
        .trim();
    if ({'对', '正确', '√', 'true', 't', 'yes', '是'}.contains(s)) {
      return true;
    }
    if ({'错', '错误', '×', 'x', 'false', 'f', 'no', '否'}.contains(s)) {
      return false;
    }
    if (s == 'a（正确）' || s == 'a(正确)') return true;
    if (s == 'b（错误）' || s == 'b(错误)') return false;
    return null;
  }

  static String _findTrueFalseOptionLabel(
    List<QuestionOption> options,
    bool verdict,
  ) {
    for (final opt in options) {
      final v = _parseTrueFalseVerdict(opt.text);
      if (v == verdict) return opt.label;
    }
    return verdict ? 'A' : 'B';
  }

  static String _formatTrueFalseAnswerText(
    List<QuestionOption> options,
    String correctLabel,
  ) {
    final matched = options.where((o) => o.label == correctLabel).toList();
    if (matched.isNotEmpty) {
      return '正确答案：$correctLabel（${matched.first.text}）';
    }
    return '正确答案：$correctLabel';
  }

  static List<String> _extractOptionLettersOrTokens(
    String raw,
    List<QuestionOption> options,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    final validLabels = options.isEmpty
        ? {'A', 'B', 'C', 'D', 'E', 'F'}
        : options.map((o) => o.label.toUpperCase()).toSet();

    // Check compact/delimited letter sequences like "B", "ACD", "A, B, D", "A、C"
    final stripped = trimmed
        .replaceFirst(RegExp(r'^(?:正确答案|标准答案|参考答案|答案)\s*[：:]\s*'), '')
        .trim();

    final letterOnlyCandidate = stripped
        .replaceAll(RegExp(r'[\s,，、;；/\|]+'), '')
        .toUpperCase();
    if (letterOnlyCandidate.isNotEmpty &&
        RegExp(r'^[A-H]+$').hasMatch(letterOnlyCandidate)) {
      final letters = letterOnlyCandidate
          .split('')
          .where(validLabels.contains)
          .toList();
      if (letters.isNotEmpty) {
        return _dedupeUpperLabels(letters);
      }
    }

    // Match exact option text if user wrote the full text of the correct option in CSV/JSON
    for (final opt in options) {
      if (opt.text.trim() == stripped) {
        return [opt.label.toUpperCase()];
      }
    }

    // Leading letter like "B（解析...）"
    final leadMatch = RegExp(r'^([A-Fa-f])(?:[\s\(\（]|$)').firstMatch(stripped);
    if (leadMatch != null) {
      final l = leadMatch.group(1)!.toUpperCase();
      if (validLabels.contains(l)) return [l];
    }

    return const [];
  }

  static List<String> _dedupeUpperLabels(Iterable<String> labels) {
    final seen = <String>{};
    final out = <String>[];
    for (final l in labels) {
      final u = l.trim().toUpperCase();
      if (u.isNotEmpty && seen.add(u)) {
        out.add(u);
      }
    }
    return out;
  }

  static String? _nonEmptyStr(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  // ---------------------------------------------------------------------------
  // 4. Deck Export Formatting (Lossless JSON & Markdown Round-Trip)
  // ---------------------------------------------------------------------------

  static String exportDeckToJson(StudyDeck deck, {bool pretty = true}) {
    final map = deck.toJson();
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(map);
    }
    return jsonEncode(map);
  }

  static String exportDeckToMarkdown(StudyDeck deck) {
    final buffer = StringBuffer();
    buffer.writeln('# ${deck.title.trim().isEmpty ? '未命名题库' : deck.title.trim()}');
    if (deck.category.trim().isNotEmpty) {
      buffer.writeln('> 分类：${deck.category.trim()}');
    }
    if (deck.subtitle.trim().isNotEmpty) {
      buffer.writeln('> 简介：${deck.subtitle.trim()}');
    }
    buffer.writeln();

    String? lastChapter;
    for (var i = 0; i < deck.questions.length; i++) {
      final q = deck.questions[i];
      final chapter = q.chapter.trim().isEmpty ? '默认章节' : q.chapter.trim();
      if (chapter != lastChapter) {
        buffer.writeln('## $chapter');
        buffer.writeln();
        lastChapter = chapter;
      }

      buffer.writeln('${i + 1}. [${q.type.label}] ${q.stem.trim()}');

      if (q.type == QuestionType.trueFalse) {
        for (final opt in q.options) {
          buffer.writeln('${opt.label}. ${opt.text}');
        }
        final label = q.correctOptionLabels.isNotEmpty
            ? q.correctOptionLabels.first
            : q.answerText.trim();
        buffer.writeln('答案：$label');
      } else if (q.type.isObjective) {
        for (final opt in q.options) {
          buffer.writeln('${opt.label}. ${opt.text}');
        }
        final ans = q.correctOptionLabels.isNotEmpty
            ? q.correctOptionLabels.join('')
            : q.answerText.trim();
        buffer.writeln('答案：$ans');
      } else {
        buffer.writeln('参考答案：');
        final points = q.effectiveAnswerPoints;
        if (points.isNotEmpty) {
          final hasMultilineDetail =
              points.any((p) => p.detail.contains('\n'));
          if (hasMultilineDetail) {
            for (var pIdx = 0; pIdx < points.length; pIdx++) {
              final p = points[pIdx];
              buffer.writeln('**${p.title}**');
              buffer.writeln(p.detail);
              if (pIdx + 1 < points.length) {
                buffer.writeln();
              }
            }
          } else {
            for (final p in points) {
              buffer.writeln('- **${p.title}**：${p.detail}');
            }
          }
        } else if (q.answerText.trim().isNotEmpty) {
          buffer.writeln(q.answerText.trim());
        } else {
          buffer.writeln('暂无参考答案');
        }
      }

      if (q.explanation.trim().isNotEmpty) {
        buffer.writeln('解析：${q.explanation.trim()}');
      }
      buffer.writeln();
    }

    return buffer.toString().trimRight();
  }
}
