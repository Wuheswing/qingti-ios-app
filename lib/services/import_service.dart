import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

import '../models/deck.dart';
import '../models/question.dart';

enum ImportFormat {
  auto('自动识别'),
  txtOrMarkdown('TXT / Word / MD'),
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
  final List<String> warnings;

  const ExtractedDocumentResult({
    required this.text,
    required this.fileName,
    required this.extension,
    this.pageCount,
    this.warnings = const [],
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

class _DocxNumberingLevel {
  final String numFmt;
  final String lvlText;
  final int start;

  const _DocxNumberingLevel({
    required this.numFmt,
    required this.lvlText,
    this.start = 1,
  });
}

class ImportService {
  const ImportService._();

  // ---------------------------------------------------------------------------
  // Built-in Sample Templates for One-Tap User Experience
  // ---------------------------------------------------------------------------

  static const String sampleMarkdownTemplate = '''# 制药工程安全复习题库
> 分类：专业课程
> 简介：涵盖单选、多选、判断、多空填空、分步解答与思考题全题型示例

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

5. [填空题] HAZOP 危险与可操作性分析中，工艺偏差的标准构成公式为：________ + ________ = 偏差。
参考答案：
第 1 空：引导词|Guide Words
第 2 空：工艺参数
解析：通过将“无、多、少、反向”等引导词与温度、压力、流量等工艺参数组合，系统识别潜在偏差。

6. [解答题] 已知某间歇硝化反应工艺温度 Tp = 60℃，最大合成反应温度 MTSR = 115℃，物料绝热诱导期 TMRad = 24h 对应的温度 TD24 = 95℃，请判断其 Stoessel 反应热风险等级并给出分步工程控制建议。
参考答案：
步骤 1：排列关键特征温度顺序。本体系满足 Tp (60℃) < TD24 (95℃) < MTSR (115℃)，未达沸点即可能触发二次分解。
步骤 2：判定 Stoessel 风险等级。因冷却失效后失控合成反应的最高温度 MTSR 已超过 TD24，属于高风险等级（4 级/5 级高危区间）。
结论：必须优先采用本质安全改造（如改为微通道连续流、控制半间歇滴加速率降低热累积），并配置独立紧急冷却与安全仪表联锁（SIS）。
解析：Stoessel 分级核心在于比较 Tp、MTSR、MTT 与 TD24 四个特征温度的相对位置。
''';

  static const String sampleCsvTemplate =
      '章节,题型,题干,选项A,选项B,选项C,选项D,答案,解析\n'
      '第 1 章 绪论,思考题,制药过程事故可体现出哪些特点？,,,,,"诱因多：多品种间歇生产易引起误投料；\n发展快：反应失控导致温压骤升；\n影响广：毒物扩散危及人员和环境。",记忆口诀：诱因多、发展快、影响广\n'
      '第 1 章 绪论,单选题,间歇式反应工艺最突出的安全风险来源是？,水电消耗恒定,人工频繁投料与非稳态热积累,连续稳态无切换,常温水相稀释,B,间歇釜式操作非稳态且人工介入多\n'
      '第 1 章 绪论,多选题,本质安全设计（ISD）的核心原则包括哪些？,最小化,替代,缓和,简化,ABCD,最小化、替代、缓和、简化四大原则\n'
      '第 2 章 热风险,判断题,只要反应釜配备了安全阀就无需评估最大绝热温升（ΔTad）。,,,,,错误,安全阀为被动泄放措施，产气过快时可能来不及泄压\n'
      '第 2 章 热风险,填空题,HAZOP 分析中标准偏差公式为：________ + ________ = 偏差。,,,,,"引导词；工艺参数",引导词与工艺参数组合推导工艺偏差\n'
      '第 2 章 热风险,解答题,当反应体系满足 Tp < TD24 < MTSR 时应如何评估与防控热失控风险？,,,,,"步骤 1：判断热失控风险等级，冷却失效后 MTSR 超过 TD24 极易诱发二次分解；\n步骤 2：优先采用半间歇控制加料速率或连续流降低物料热累积；\n结论：辅以独立紧急冷却、抑制剂注入与泄爆等保护层措施。",紧扣特征温度排序与本质安全优先原则\n';

  static const String sampleJsonTemplate = '''{
  "title": "制药安全全题型精选示例",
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
    },
    {
      "chapter": "第 1 章 绪论",
      "type": "multipleChoice",
      "stem": "制药过程本质安全设计（ISD）通常遵循哪些核心原则？",
      "options": [
        {"label": "A", "text": "最小化（Minimize）"},
        {"label": "B", "text": "替代（Substitute）"},
        {"label": "C", "text": "缓和（Moderate）"},
        {"label": "D", "text": "简化（Simplify）"}
      ],
      "correctOptionLabels": ["A", "B", "C", "D"],
      "explanation": "ISD 四大核心原则为最小化、替代、缓和与简化。"
    },
    {
      "chapter": "第 2 章 反应热风险评估",
      "type": "trueFalse",
      "stem": "微通道连续流反应器持液量极小、传热能力强，适合强放热硝化工艺的本质安全改造。",
      "options": [
        {"label": "A", "text": "正确"},
        {"label": "B", "text": "错误"}
      ],
      "correctOptionLabels": ["A"],
      "explanation": "微反应器显著降低在线危险物料存量并提升移热效率。"
    },
    {
      "chapter": "第 2 章 反应热风险评估",
      "type": "fillBlank",
      "stem": "HAZOP 分析中，标准偏差公式为：________ + ________ = 偏差。",
      "blankAnswers": ["引导词|Guide Words", "工艺参数"],
      "explanation": "引导词与温度、压力、流量等工艺参数组合得到偏差。"
    },
    {
      "chapter": "第 2 章 反应热风险评估",
      "type": "essay",
      "stem": "简述当冷却失效后 MTSR 超过 TD24 时的热风险判定步骤与工程防控方案。",
      "answerPoints": [
        {"title": "步骤 1：风险判定", "detail": "MTSR > TD24 表明目标反应失控放热会直接触发二次分解，属于高风险热失控场景。"},
        {"title": "步骤 2：本质安全降风险", "detail": "通过半间歇控速滴加、稀释或改用微通道连续流反应器，降低物料累积度与 MTSR。"},
        {"title": "结论：多重保护层", "detail": "结合独立紧急冷却、联锁切断进料（SIS）及紧急泄放设施构成纵深防御。"}
      ],
      "explanation": "优先从源头降低 MTSR，再配置工程保护层。"
    }
  ]
}''';

  // ---------------------------------------------------------------------------
  // Document, Word (.docx / .doc) & PDF Byte Stream Extraction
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

    // 1. PDF (%PDF-)
    final isPdfMagic = bytes.length >= 5 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2D; // -

    if (ext == 'pdf' || isPdfMagic) {
      return _extractPdfBytes(bytes, fileName: fileName);
    }

    // 2. Word .docx / OOXML ZIP (PK\x03\x04)
    final isZipMagic = bytes.length >= 4 &&
        bytes[0] == 0x50 && // P
        bytes[1] == 0x4B && // K
        bytes[2] == 0x03 &&
        bytes[3] == 0x04;

    if (ext == 'docx' || isZipMagic) {
      final docxResult = _tryExtractDocxBytes(bytes, fileName: fileName);
      if (docxResult != null) return docxResult;
      if (ext == 'docx') {
        throw const FormatException('无法解析该 .docx Word 文档，请确认文件未损坏或未加密');
      }
    }

    // 3. Legacy .doc (OLE2 binary, Word 2003 XML, HTML-disguised .doc, or RTF)
    final isOle2Magic = bytes.length >= 8 &&
        bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0 &&
        bytes[4] == 0xA1 &&
        bytes[5] == 0xB1 &&
        bytes[6] == 0x1A &&
        bytes[7] == 0xE1;

    if (ext == 'doc' || ext == 'rtf' || isOle2Magic) {
      return _extractLegacyDocOrRtfBytes(
        bytes,
        fileName: fileName,
        ext: ext.isEmpty ? 'doc' : ext,
        isOle2Magic: isOle2Magic,
      );
    }

    // 4. Plain text / JSON / CSV / Markdown (UTF-8, UTF-16, or GBK)
    final decoded = decodeTextBytes(bytes);
    return ExtractedDocumentResult(
      text: _normalizeNewlines(decoded),
      fileName: fileName,
      extension: ext.isEmpty ? 'txt' : ext,
    );
  }

  /// Pure-Dart OOXML `.docx` reader supporting paragraphs, Heading styles,
  /// Word automatic numbering (`1.`, `A.`), line breaks, and Word `<w:tbl>` tables.
  static ExtractedDocumentResult? _tryExtractDocxBytes(
    Uint8List bytes, {
    required String fileName,
  }) {
    if (bytes.isEmpty) return null;
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      return null;
    }

    ArchiveFile? docEntry;
    ArchiveFile? stylesEntry;
    ArchiveFile? numberingEntry;

    for (final file in archive.files) {
      if (!file.isFile) continue;
      final normalizedName = file.name.replaceAll('\\', '/').toLowerCase();
      if (normalizedName == 'word/document.xml') {
        docEntry = file;
      } else if (normalizedName == 'word/styles.xml') {
        stylesEntry = file;
      } else if (normalizedName == 'word/numbering.xml') {
        numberingEntry = file;
      }
    }

    if (docEntry == null) return null;

    final docXmlStr = utf8.decode(docEntry.content, allowMalformed: true);
    final XmlDocument docXml;
    try {
      docXml = XmlDocument.parse(docXmlStr);
    } catch (_) {
      return null;
    }

    // 1. Parse Heading style mappings from word/styles.xml (if present)
    final headingLevelsByStyleId = <String, int>{
      'heading1': 1,
      'heading 1': 1,
      '1': 1,
      '标题1': 1,
      '标题 1': 1,
      'heading2': 2,
      'heading 2': 2,
      '2': 2,
      '标题2': 2,
      '标题 2': 2,
      'heading3': 3,
      'heading 3': 3,
      '3': 3,
      '标题3': 3,
      '标题 3': 3,
    };
    if (stylesEntry != null) {
      try {
        final stylesXml = XmlDocument.parse(
          utf8.decode(stylesEntry.content, allowMalformed: true),
        );
        for (final styleEl in stylesXml.findAllElements(
          'style',
          namespace: '*',
        )) {
          final styleId = _xmlAttr(styleEl, 'styleId')?.trim();
          if (styleId == null || styleId.isEmpty) continue;
          String? nameVal;
          int? outlineVal;
          for (final child in styleEl.childElements) {
            if (child.localName == 'name') {
              nameVal = _xmlAttr(child, 'val');
            } else if (child.localName == 'pPr') {
              for (final pChild in child.childElements) {
                if (pChild.localName == 'outlineLvl') {
                  outlineVal = int.tryParse(_xmlAttr(pChild, 'val') ?? '');
                }
              }
            }
          }
          final lowerName = (nameVal ?? '').trim().toLowerCase();
          final headingMatch = RegExp(
            r'^(?:heading|标题|title)\s*([1-6])$',
          ).firstMatch(lowerName);
          if (headingMatch != null) {
            headingLevelsByStyleId[styleId.toLowerCase()] = int.parse(
              headingMatch.group(1)!,
            );
          } else if (outlineVal != null && outlineVal >= 0 && outlineVal <= 2) {
            headingLevelsByStyleId[styleId.toLowerCase()] = outlineVal + 1;
          }
        }
      } catch (_) {
        // Ignore optional styles.xml errors
      }
    }

    // 2. Parse automatic numbering definitions from word/numbering.xml (if present)
    final numIdToAbstractId = <String, String>{};
    final abstractLevels = <String, Map<int, _DocxNumberingLevel>>{};
    if (numberingEntry != null) {
      try {
        final numXml = XmlDocument.parse(
          utf8.decode(numberingEntry.content, allowMalformed: true),
        );
        for (final absEl in numXml.findAllElements(
          'abstractNum',
          namespace: '*',
        )) {
          final absId = _xmlAttr(absEl, 'abstractNumId');
          if (absId == null) continue;
          final levelMap = <int, _DocxNumberingLevel>{};
          for (final lvlEl in absEl.childElements) {
            if (lvlEl.localName != 'lvl') continue;
            final ilvl = int.tryParse(_xmlAttr(lvlEl, 'ilvl') ?? '0') ?? 0;
            var fmt = 'decimal';
            var txt = '%1.';
            var start = 1;
            for (final c in lvlEl.childElements) {
              if (c.localName == 'numFmt') {
                fmt = _xmlAttr(c, 'val') ?? fmt;
              } else if (c.localName == 'lvlText') {
                txt = _xmlAttr(c, 'val') ?? txt;
              } else if (c.localName == 'start') {
                start = int.tryParse(_xmlAttr(c, 'val') ?? '1') ?? 1;
              }
            }
            levelMap[ilvl] = _DocxNumberingLevel(
              numFmt: fmt,
              lvlText: txt,
              start: start,
            );
          }
          abstractLevels[absId] = levelMap;
        }
        for (final numEl in numXml.findAllElements('num', namespace: '*')) {
          final numId = _xmlAttr(numEl, 'numId');
          if (numId == null) continue;
          for (final c in numEl.childElements) {
            if (c.localName == 'abstractNumId') {
              final absId = _xmlAttr(c, 'val');
              if (absId != null) {
                numIdToAbstractId[numId] = absId;
              }
            }
          }
        }
      } catch (_) {
        // Ignore optional numbering.xml errors
      }
    }

    final counters = <String, int>{};

    String nextAutoListPrefix(String numId, int ilvl) {
      final counterKey = '$numId:$ilvl';
      // Reset deeper sub-levels whenever parent level increments
      counters.removeWhere((k, _) {
        if (!k.startsWith('$numId:')) return false;
        final lvl = int.tryParse(k.split(':').last) ?? 0;
        return lvl > ilvl;
      });

      final absId = numIdToAbstractId[numId];
      final levelMap = absId != null ? abstractLevels[absId] : null;
      final levelDef = levelMap != null ? levelMap[ilvl] : null;
      final start = levelDef?.start ?? 1;
      final current = (counters[counterKey] ?? (start - 1)) + 1;
      counters[counterKey] = current;

      final fmt = levelDef?.numFmt ?? 'decimal';
      if (fmt == 'bullet') {
        return '- ';
      }

      String formattedToken;
      if (fmt == 'upperLetter') {
        final idx = (current - 1).clamp(0, 25).toInt();
        formattedToken = String.fromCharCode(65 + idx);
      } else if (fmt == 'lowerLetter') {
        final idx = (current - 1).clamp(0, 25).toInt();
        formattedToken = String.fromCharCode(97 + idx);
      } else {
        formattedToken = '$current';
      }

      final pattern = levelDef?.lvlText ?? '%${ilvl + 1}.';
      var rendered = pattern.replaceAll('%${ilvl + 1}', formattedToken);
      if (!rendered.contains(formattedToken)) {
        rendered = '$formattedToken.';
      }
      // Ensure trailing punctuation/space so question & option parsers recognize `1. ` / `A. `
      if (!RegExp(r'[\.\、\)\）:：\s]$').hasMatch(rendered)) {
        rendered = '$rendered. ';
      } else if (!rendered.endsWith(' ')) {
        rendered = '$rendered ';
      }
      return rendered;
    }

    final outputBlocks = <String>[];
    var estimatedPageBreaks = 1;

    final body = docXml
        .findAllElements('body', namespace: '*')
        .cast<XmlElement?>()
        .firstWhere((_) => true, orElse: () => null);
    final rootNodes = body?.childElements ?? docXml.rootElement.childElements;

    for (final node in rootNodes) {
      if (node.localName == 'p') {
        estimatedPageBreaks += _countDocxPageBreaks(node);
        final line = _extractDocxParagraph(
          node,
          headingLevelsByStyleId: headingLevelsByStyleId,
          nextAutoListPrefix: nextAutoListPrefix,
        );
        if (line.isNotEmpty) {
          outputBlocks.add(line);
        }
      } else if (node.localName == 'tbl') {
        final tableText = _extractDocxTable(node);
        if (tableText.isNotEmpty) {
          outputBlocks.add(tableText);
        }
      } else if (node.localName == 'sdt') {
        // Structured document tags (content controls)
        for (final p in node.findAllElements('p', namespace: '*')) {
          final line = _extractDocxParagraph(
            p,
            headingLevelsByStyleId: headingLevelsByStyleId,
            nextAutoListPrefix: nextAutoListPrefix,
          );
          if (line.isNotEmpty) {
            outputBlocks.add(line);
          }
        }
      }
    }

    final combined = outputBlocks
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return ExtractedDocumentResult(
      text: combined,
      pageCount: estimatedPageBreaks > 1 ? estimatedPageBreaks : null,
      fileName: fileName,
      extension: 'docx',
    );
  }

  static int _countDocxPageBreaks(XmlElement p) {
    var breaks = 0;
    for (final el in p.descendants.whereType<XmlElement>()) {
      if (el.localName == 'lastRenderedPageBreak') {
        breaks++;
      } else if (el.localName == 'br' && _xmlAttr(el, 'type') == 'page') {
        breaks++;
      }
    }
    return breaks;
  }

  static String _extractDocxParagraph(
    XmlElement p, {
    required Map<String, int> headingLevelsByStyleId,
    required String Function(String numId, int ilvl) nextAutoListPrefix,
  }) {
    int? headingLevel;
    String? numId;
    var ilvl = 0;

    for (final child in p.childElements) {
      if (child.localName == 'pPr') {
        for (final pr in child.childElements) {
          if (pr.localName == 'pStyle') {
            final styleVal = (_xmlAttr(pr, 'val') ?? '').trim().toLowerCase();
            headingLevel ??= headingLevelsByStyleId[styleVal];
          } else if (pr.localName == 'outlineLvl') {
            final lvl = int.tryParse(_xmlAttr(pr, 'val') ?? '');
            if (lvl != null && lvl >= 0 && lvl <= 2) {
              headingLevel ??= lvl + 1;
            }
          } else if (pr.localName == 'numPr') {
            for (final n in pr.childElements) {
              if (n.localName == 'numId') {
                final v = _xmlAttr(n, 'val');
                if (v != null && v != '0') numId = v;
              } else if (n.localName == 'ilvl') {
                ilvl = int.tryParse(_xmlAttr(n, 'val') ?? '0') ?? 0;
              }
            }
          }
        }
      }
    }

    final text = _extractDocxInlineText(p).trim();
    if (text.isEmpty) return '';

    if (headingLevel != null && headingLevel >= 1 && headingLevel <= 3) {
      if (!text.startsWith('#')) {
        return '${'#' * headingLevel} $text';
      }
      return text;
    }

    if (numId != null) {
      final alreadyNumbered = RegExp(
        r'^(?:\d+[\.\、\)]|[\(\（]?\d+[\)\）]|[A-Fa-f][\.\、\)\）]|\([A-Fa-f]\))',
      ).hasMatch(text);
      final prefix = nextAutoListPrefix(numId, ilvl);
      if (!alreadyNumbered) {
        return '$prefix$text';
      }
    }

    return text;
  }

  static String _extractDocxInlineText(XmlNode root) {
    final buf = StringBuffer();
    void walk(XmlNode node) {
      if (node is XmlElement) {
        final name = node.localName;
        if (name == 't' || name == 'delText') {
          if (name == 't') {
            buf.write(node.innerText);
          }
          return;
        }
        if (name == 'tab') {
          buf.write('  ');
          return;
        }
        if (name == 'br' || name == 'cr') {
          buf.write('\n');
          return;
        }
      }
      for (final child in node.children) {
        walk(child);
      }
    }

    walk(root);
    return buf.toString();
  }

  /// Extracts Word `<w:tbl>` tables. If the table has recognizable question-bank
  /// headers (`题目/题干`, `答案`, `选项A`...), converts each row into clean structured
  /// question blocks; otherwise converts rows into readable lines.
  static String _extractDocxTable(XmlElement tbl) {
    final rows = <List<String>>[];
    for (final tr in tbl.childElements) {
      if (tr.localName != 'tr') continue;
      final rowCells = <String>[];
      for (final tc in tr.childElements) {
        if (tc.localName != 'tc') continue;
        final cellParagraphs = <String>[];
        for (final p in tc.childElements) {
          if (p.localName == 'p') {
            final t = _extractDocxInlineText(p).trim();
            if (t.isNotEmpty) cellParagraphs.add(t);
          }
        }
        rowCells.add(cellParagraphs.join('\n').trim());
      }
      if (rowCells.any((c) => c.isNotEmpty)) {
        rows.add(rowCells);
      }
    }

    if (rows.isEmpty) return '';

    final colMap = _detectCsvHeaderMapping(rows.first);
    if (colMap != null && rows.length >= 2) {
      final blocks = <String>[];
      for (var r = 1; r < rows.length; r++) {
        final cells = rows[r];
        String cell(String key) {
          final idx = colMap[key];
          if (idx == null || idx < 0 || idx >= cells.length) return '';
          return cells[idx].trim();
        }

        final stem = cell('stem');
        if (stem.isEmpty) continue;
        final buf = StringBuffer();
        final chap = cell('chapter');
        if (chap.isNotEmpty) {
          buf.writeln('## $chap');
        }
        final qType = cell('type');
        if (qType.isNotEmpty) {
          buf.writeln('$r. [$qType] $stem');
        } else {
          buf.writeln('$r. $stem');
        }
        for (final label in ['A', 'B', 'C', 'D', 'E', 'F']) {
          final opt = cell('opt$label');
          if (opt.isNotEmpty) {
            buf.writeln('$label. ${_stripLeadingOptionLabel(opt, label)}');
          }
        }
        final combinedOpts = cell('options');
        if (combinedOpts.isNotEmpty) {
          buf.writeln(combinedOpts);
        }
        final ans = cell('answer');
        if (ans.isNotEmpty) {
          buf.writeln('参考答案：\n$ans');
        }
        final exp = cell('explanation');
        if (exp.isNotEmpty) {
          buf.writeln('解析：$exp');
        }
        blocks.add(buf.toString().trim());
      }
      if (blocks.isNotEmpty) {
        return '\n${blocks.join('\n\n')}\n';
      }
    }

    // 2-column Q&A / Term-Definition Word table without header
    if (rows.every((r) => r.length == 2) && rows.length >= 2) {
      final lines = <String>[];
      for (var i = 0; i < rows.length; i++) {
        final left = rows[i][0];
        final right = rows[i][1];
        if (left.isEmpty && right.isEmpty) continue;
        if (right.isNotEmpty) {
          lines.add('${i + 1}. $left\n参考答案：\n$right');
        } else {
          lines.add(left);
        }
      }
      return '\n${lines.join('\n\n')}\n';
    }

    return rows.map((r) => r.where((c) => c.isNotEmpty).join(' | ')).join('\n');
  }

  static String? _xmlAttr(XmlElement el, String localName) {
    for (final attr in el.attributes) {
      if (attr.name.local == localName) return attr.value;
    }
    return null;
  }

  /// Handles `.doc` and `.rtf` files:
  /// 1) HTML-exported `.doc` (common in Chinese exam websites)
  /// 2) Word 2003 XML `.doc` (`<w:wordDocument>` / `<pkg:package>`)
  /// 3) RTF `.doc` / `.rtf` (`{\rtf1...`)
  /// 4) Legacy Word 97-2003 OLE2 binary `.doc` (`D0 CF 11 E0`) best-effort text scan
  static ExtractedDocumentResult _extractLegacyDocOrRtfBytes(
    Uint8List bytes, {
    required String fileName,
    required String ext,
    required bool isOle2Magic,
  }) {
    if (!isOle2Magic) {
      final decoded = _normalizeNewlines(decodeTextBytes(bytes)).trim();
      final lowerPrefix = decoded.length > 400
          ? decoded.substring(0, 400).toLowerCase()
          : decoded.toLowerCase();

      // Case A: Word 2003 XML saved as .doc
      if (lowerPrefix.contains('<?xml') ||
          lowerPrefix.contains('<w:worddocument') ||
          lowerPrefix.contains('<pkg:package')) {
        try {
          final xmlDoc = XmlDocument.parse(decoded);
          final paras = <String>[];
          for (final p in xmlDoc.findAllElements('p', namespace: '*')) {
            final t = _extractDocxInlineText(p).trim();
            if (t.isNotEmpty) paras.add(t);
          }
          if (paras.isNotEmpty) {
            return ExtractedDocumentResult(
              text: paras.join('\n'),
              fileName: fileName,
              extension: ext,
            );
          }
        } catch (_) {
          // Fall through
        }
      }

      // Case B: HTML saved with .doc extension
      if (lowerPrefix.contains('<html') ||
          lowerPrefix.contains('<!doctype') ||
          lowerPrefix.contains('<body') ||
          lowerPrefix.contains('<p>') ||
          lowerPrefix.contains('<div')) {
        final doc = html_parser.parse(decoded);
        doc
            .querySelectorAll('script, style, noscript, meta, link')
            .forEach((e) => e.remove());
        final lines = _extractLinesFromHtmlNode(doc.body ?? doc.documentElement);
        return ExtractedDocumentResult(
          text: lines,
          fileName: fileName,
          extension: ext,
        );
      }

      // Case C: RTF saved as .doc or .rtf
      if (decoded.startsWith(r'{\rtf')) {
        final rtfText = _stripRtfToPlainText(decoded);
        return ExtractedDocumentResult(
          text: rtfText,
          fileName: fileName,
          extension: ext,
        );
      }

      return ExtractedDocumentResult(
        text: decoded,
        fileName: fileName,
        extension: ext,
      );
    }

    // Case D: Binary OLE2 Compound Document (.doc Word 97-2003)
    final extracted = _extractReadableTextFromOle2Doc(bytes);
    if (extracted.trim().isEmpty) {
      throw const FormatException(
        '该文件为旧版二进制 .doc 格式，建议在 Word 或 WPS 中「另存为 .docx」后再导入以完整保留章节与排版',
      );
    }
    return ExtractedDocumentResult(
      text: extracted,
      fileName: fileName,
      extension: 'doc',
      warnings: const [
        '已从旧版 .doc 二进制文档提取文本；若存在少量排版缺失，可在 Word/WPS 另存为 .docx 导入',
      ],
    );
  }

  static String _extractLinesFromHtmlNode(html_dom.Node? node) {
    if (node == null) return '';
    final buf = StringBuffer();
    const blockTags = {
      'p',
      'div',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'li',
      'tr',
      'br',
      'section',
      'article',
    };

    void walk(html_dom.Node n) {
      if (n is html_dom.Text) {
        buf.write(n.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' '));
        return;
      }
      if (n is html_dom.Element) {
        final tag = n.localName?.toLowerCase() ?? '';
        if (tag == 'br') {
          buf.write('\n');
          return;
        }
        if (tag == 'h1') buf.write('\n# ');
        if (tag == 'h2') buf.write('\n## ');
        if (tag == 'h3') buf.write('\n### ');
        for (final c in n.nodes) {
          walk(c);
        }
        if (tag == 'td' || tag == 'th') {
          buf.write('  ');
        } else if (blockTags.contains(tag)) {
          buf.write('\n');
        }
      }
    }

    walk(node);
    return buf
        .toString()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .join('\n');
  }

  static String _stripRtfToPlainText(String rtf) {
    var s = rtf
        .replaceAll(r'\par', '\n')
        .replaceAll(r'\line', '\n')
        .replaceAll(r'\tab', '  ');
    // Decode \uNNNN? Unicode escapes
    s = s.replaceAllMapped(RegExp(r'\\u(-?\d+)\??'), (m) {
      var code = int.tryParse(m.group(1)!) ?? 32;
      if (code < 0) code += 65536;
      return String.fromCharCode(code);
    });
    // Strip fonttbl/colortbl/stylesheet header groups & remaining control words
    s = s.replaceAll(
      RegExp(r'\{\\\*?[a-z]+tbl[\s\S]*?\}', caseSensitive: false),
      '',
    );
    s = s.replaceAll(RegExp(r"\\'[0-9a-fA-F]{2}"), '');
    s = s.replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), '');
    s = s.replaceAll(RegExp(r'[{}]'), '');
    return _normalizeNewlines(s)
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .join('\n');
  }

  /// Scans Word 97-2003 OLE2 binary bytes for UTF-16LE Chinese+ASCII runs.
  static String _extractReadableTextFromOle2Doc(Uint8List bytes) {
    final segments = <String>[];
    for (final parity in [0, 1]) {
      final buf = StringBuffer();
      var cjkCount = 0;

      void flush() {
        final s = buf.toString().trim();
        if (s.length >= 6 && cjkCount >= 2) {
          segments.add(s);
        }
        buf.clear();
        cjkCount = 0;
      }

      for (var i = parity; i + 1 < bytes.length; i += 2) {
        final code = bytes[i] | (bytes[i + 1] << 8);
        if (code == 0x000D || code == 0x000A) {
          buf.write('\n');
        } else if (code == 0x0009) {
          buf.write('  ');
        } else if ((code >= 0x0020 && code <= 0x007E) ||
            (code >= 0x4E00 && code <= 0x9FFF) ||
            (code >= 0x3000 && code <= 0x303F) ||
            (code >= 0xFF01 && code <= 0xFF5E) ||
            (code >= 0x2014 && code <= 0x2026) ||
            (code >= 0x2460 && code <= 0x2473)) {
          if (code >= 0x4E00 && code <= 0x9FFF) cjkCount++;
          buf.writeCharCode(code);
        } else {
          flush();
        }
      }
      flush();
    }

    if (segments.isEmpty) return '';
    // Keep substantive segments containing Chinese text (filtering OLE property noise)
    final filtered = segments
        .where((s) => !s.contains('Microsoft Office') && !s.contains('Normal.dot'))
        .toList();
    return _normalizeNewlines(filtered.join('\n'))
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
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

  /// Decodes UTF-8 (with or without BOM), UTF-16 LE/BE, GBK/GB18030, or Latin-1.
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

    // Strict UTF-8 first
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      // Non-UTF-8 bytes (very common for Chinese Windows GBK/GB2312 .json/.csv/.txt)
      try {
        final gbkDecoded = gbk.decode(bytes, allowMalformed: true);
        final replacementCount = '\uFFFD'.allMatches(gbkDecoded).length;
        if (replacementCount * 10 <= gbkDecoded.length) {
          return gbkDecoded;
        }
      } catch (_) {
        // Fallback below
      }

      final malformedDecoded = utf8.decode(bytes, allowMalformed: true);
      final replacementCount = '\uFFFD'.allMatches(malformedDecoded).length;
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
    if (lowerName.endsWith('.json') || lowerName.endsWith('.jsonl')) {
      return ImportFormat.json;
    }
    if (lowerName.endsWith('.csv') || lowerName.endsWith('.tsv')) {
      return ImportFormat.csv;
    }
    if (lowerName.endsWith('.docx') ||
        lowerName.endsWith('.doc') ||
        lowerName.endsWith('.pdf')) {
      return ImportFormat.txtOrMarkdown;
    }

    final trimmed = _stripMarkdownCodeFence(content.trim());
    if (_looksLikeJsonOrJsonl(trimmed)) {
      final (decoded, _) = _lenientJsonDecode(trimmed);
      if (decoded != null) {
        return ImportFormat.json;
      }
      // Even if syntax has an error, if it clearly starts with JSON object/array syntax,
      // route to JSON parser so the user receives a clear JSON syntax diagnostic!
      if (RegExp(r'^[\[\{]\s*["“‘\{\[]').hasMatch(trimmed)) {
        return ImportFormat.json;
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

  static bool _looksLikeJsonOrJsonl(String trimmed) {
    if (trimmed.isEmpty) return false;
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      return true;
    }
    // JSON wrapped in JS assignment e.g. `const questions = [...]` or `export default [...]`
    if (RegExp(
      r'^(?:export\s+default|(?:const|let|var)\s+\w+\s*=)\s*[\[\{]',
    ).hasMatch(trimmed)) {
      return true;
    }
    // JSONL: multiple lines each starting with `{` and ending with `}`
    final nonEmptyLines = trimmed
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (nonEmptyLines.length >= 2 &&
        nonEmptyLines.every((l) => l.startsWith('{') && l.endsWith('}'))) {
      return true;
    }
    return false;
  }

  static bool _looksLikeCsv(String content) {
    final lines = content
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return false;

    final firstLine = lines.first;
    if (RegExp(
      r'^(?:#{1,6}\s|>\s|第\s*[0-9一二三四五六七八九十百零]+\s*[章节篇单元]|(?:\d+[\.\、\)]|[\(\[【][^\]】\)]+[\]】\)]|Q\d*[:：\.]))',
      caseSensitive: false,
    ).hasMatch(firstLine)) {
      return false;
    }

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
    final exactFence = RegExp(
      r'^```(?:json|jsonl|csv|markdown|md|txt|javascript|js)?\s*\n([\s\S]*?)\n```$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (exactFence != null) {
      return exactFence.group(1)!.trim();
    }
    // Embedded code fence inside surrounding AI explanation text
    final embeddedFence = RegExp(
      r'```(?:json|jsonl)\s*\n([\s\S]*?)\n```',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (embeddedFence != null) {
      return embeddedFence.group(1)!.trim();
    }
    return trimmed;
  }

  // ---------------------------------------------------------------------------
  // 1. Universal Resilient JSON Parser (All Dialects & Nested Schemas)
  // ---------------------------------------------------------------------------

  static ImportParseResult parseJson(
    String rawJson, {
    String defaultDeckId = 'imported_deck',
  }) {
    final cleaned = _stripMarkdownCodeFence(_normalizeNewlines(rawJson));
    final (decodedRaw, decodeError) = _lenientJsonDecode(cleaned);

    if (decodedRaw == null) {
      return ImportParseResult(
        questions: const [],
        detectedFormat: ImportFormat.json,
        warnings: [
          'JSON 语法解析失败（请检查括号、引号或逗号是否完整）：${decodeError ?? '格式有误'}',
        ],
      );
    }

    // Unwrap double-encoded JSON strings (e.g. `json.dumps(json.dumps(data))`)
    dynamic decoded = decodedRaw;
    if (decoded is String) {
      final (inner, _) = _lenientJsonDecode(decoded);
      if (inner != null) decoded = inner;
    }

    // Fallback if decoded JSON is actually a single big Markdown/TXT string
    if (decoded is String && decoded.trim().isNotEmpty) {
      return parseTxtOrMarkdown(decoded, defaultDeckId: defaultDeckId);
    }

    String? title;
    String? category;
    String? subtitle;
    final questions = <Question>[];
    final warnings = <String>[];
    final seenSampleKeys = <String>{};

    void extractDeckMetadata(Map<String, dynamic> map) {
      title ??= _lookupMapString(map, const [
        'decktitle',
        'bankname',
        'banktitle',
        'papername',
        'papertitle',
        'coursename',
        'subjectname',
        '题库名称',
        '题库名',
        '试卷名称',
        '试卷标题',
        '科目名称',
      ]);
      // Only take generic `title` / `name` as deck title if this object is a container, not a single question
      if (_isContainerMap(map)) {
        title ??= _lookupMapString(map, const [
          'title',
          'name',
          'course',
          'subject',
          '标题',
          '名称',
          '科目',
        ]);
      }
      category ??= _lookupMapString(map, const [
        'category',
        'tag',
        'group',
        '分类',
        '类别',
      ]);
      subtitle ??= _lookupMapString(map, const [
        'subtitle',
        'description',
        'summary',
        'intro',
        '简介',
        '副标题',
        '说明',
      ]);
    }

    void collectNode(
      dynamic node, {
      String? inheritedChapter,
      QuestionType? inheritedType,
      int depth = 0,
    }) {
      if (node == null || depth > 12) return;

      if (node is List) {
        if (node.isEmpty) return;

        // Case A: 2D Table Array `[ ["题目", "答案"], ["...", "..."] ]`
        if (node.every((e) => e is List)) {
          final tableRows = node
              .cast<List>()
              .map((r) => r.map((c) => (c ?? '').toString().trim()).toList())
              .where((r) => r.any((c) => c.isNotEmpty))
              .toList();
          if (tableRows.isNotEmpty) {
            final colMap = _detectCsvHeaderMapping(tableRows.first);
            final startIdx = colMap != null ? 1 : 0;
            for (var r = startIdx; r < tableRows.length; r++) {
              final q = colMap != null
                  ? _questionFromMappedCsvRow(
                      tableRows[r],
                      colMap,
                      index: questions.length,
                      defaultDeckId: defaultDeckId,
                    )
                  : _questionFromHeaderlessCsvRow(
                      tableRows[r],
                      index: questions.length,
                      defaultDeckId: defaultDeckId,
                    );
              if (q != null) {
                questions.add(
                  _applyInheritedContext(q, inheritedChapter, inheritedType),
                );
              }
            }
          }
          return;
        }

        // Case B: List of objects or nested lists
        for (final item in node) {
          collectNode(
            item,
            inheritedChapter: inheritedChapter,
            inheritedType: inheritedType,
            depth: depth + 1,
          );
        }
        return;
      }

      if (node is Map) {
        final map = Map<String, dynamic>.from(
          node.map((k, v) => MapEntry(k.toString(), v)),
        );
        if (map.isEmpty) return;

        for (final k in map.keys.take(10)) {
          seenSampleKeys.add(k);
        }

        if (depth <= 2) {
          extractDeckMetadata(map);
        }

        // Case 1: Pandas `orient='split'` / tabular `{ "columns": [...], "data": [[...]] }`
        final splitRows = _tryTransposeSplitTableJson(map);
        if (splitRows != null) {
          collectNode(
            splitRows,
            inheritedChapter: inheritedChapter,
            inheritedType: inheritedType,
            depth: depth + 1,
          );
          return;
        }

        // Case 2: Pandas default `df.to_json()` (`orient='columns'`):
        // `{ "题目": {"0": "...", "1": "..."}, "答案": {"0": "...", "1": "..."} }`
        // or `{ "题目": ["...", "..."], "答案": ["...", "..."] }`
        final columnarRows = _tryTransposeColumnarJson(map);
        if (columnarRows != null) {
          collectNode(
            columnarRows,
            inheritedChapter: inheritedChapter,
            inheritedType: inheritedType,
            depth: depth + 1,
          );
          return;
        }

        // Case 3: Check if this Map is a Container holding child question collections
        // (e.g. Deck, API response `{code, data: {list: [...]}}`, Chapter `{name: "第1章", questions: [...]}`)
        if (_isContainerMap(map)) {
          final containerChapter =
              _extractContainerChapterName(map) ?? inheritedChapter;
          final containerType =
              _extractExplicitTypeFromRaw(
                _lookupMapString(map, _typeAliases),
              ) ??
              inheritedType;

          var traversedChildCollection = false;
          for (final entry in map.entries) {
            final val = entry.value;
            if (val is List || val is Map) {
              final keyTrimmed = entry.key.trim();
              final keyAsType = _tryParseStrictQuestionTypeKey(keyTrimmed);
              final nextType = keyAsType ?? containerType;
              final nextChapter =
                  (keyAsType == null &&
                      !_isGenericContainerKey(keyTrimmed) &&
                      !RegExp(r'^\d+$').hasMatch(keyTrimmed))
                  ? keyTrimmed
                  : containerChapter;

              final before = questions.length;
              collectNode(
                val,
                inheritedChapter: nextChapter,
                inheritedType: nextType,
                depth: depth + 1,
              );
              if (questions.length > before) {
                traversedChildCollection = true;
              }
            }
          }
          if (traversedChildCollection) return;
        }

        // Case 4: Try parsing this Map directly as a single Question object!
        final directQuestion = _questionFromFlexibleJson(
          map,
          index: questions.length,
          defaultDeckId: defaultDeckId,
          inheritedChapter: inheritedChapter,
          inheritedType: inheritedType,
        );
        if (directQuestion != null) {
          questions.add(directQuestion);
          return;
        }

        // Case 5: Dictionary of `id -> QuestionMap` (e.g. `{"0": {...}, "1": {...}}`)
        // or `chapterName -> List/Map`
        var foundNested = false;
        for (final entry in map.entries) {
          final v = entry.value;
          if (v is List || v is Map) {
            final keyTrimmed = entry.key.trim();
            final keyAsType = _tryParseStrictQuestionTypeKey(keyTrimmed);
            final nextChapter =
                (keyAsType == null &&
                    !_isGenericContainerKey(keyTrimmed) &&
                    !RegExp(r'^\d+$').hasMatch(keyTrimmed))
                ? keyTrimmed
                : inheritedChapter;
            final before = questions.length;
            collectNode(
              v,
              inheritedChapter: nextChapter,
              inheritedType: keyAsType ?? inheritedType,
              depth: depth + 1,
            );
            if (questions.length > before) {
              foundNested = true;
            }
          }
        }
        if (foundNested) return;

        // Case 6: Simple Key-Value Flashcard dictionary `{"问题1？": "答案1", "问题2？": "答案2"}`
        if (depth == 0 &&
            map.entries.every(
              (e) =>
                  e.value is String || e.value is num || e.value is bool,
            )) {
          final kvQuestions = <Question>[];
          for (final entry in map.entries) {
            final k = entry.key.trim();
            final v = (entry.value ?? '').toString().trim();
            if (k.isEmpty ||
                v.isEmpty ||
                _isMetadataOnlyKey(_normalizeJsonKey(k))) {
              continue;
            }
            kvQuestions.add(
              _buildNormalizedQuestion(
                id: '${defaultDeckId}_q_${questions.length + kvQuestions.length}',
                deckId: defaultDeckId,
                chapter: inheritedChapter ?? '默认章节',
                orderIndex: questions.length + kvQuestions.length,
                explicitType: inheritedType,
                stem: k,
                options: const [],
                explicitCorrectLabels: const [],
                rawAnswerText: v,
                explicitAnswerPoints: const [],
                explanation: '',
              ),
            );
          }
          if (kvQuestions.isNotEmpty) {
            questions.addAll(kvQuestions);
          }
        }
      }
    }

    collectNode(decoded);

    if (questions.isEmpty) {
      final keyHint = seenSampleKeys.isEmpty
          ? ''
          : '（检测到的 JSON 字段：${seenSampleKeys.take(8).join(', ')}）';
      warnings.add('JSON 解析成功，但未识别出有效题目字段$keyHint。请确保包含题干（如 question / stem / 题目 / 题干）等字段');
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

  static Question _applyInheritedContext(
    Question q,
    String? inheritedChapter,
    QuestionType? inheritedType,
  ) {
    var out = q;
    if (inheritedChapter != null &&
        inheritedChapter.trim().isNotEmpty &&
        (out.chapter.isEmpty || out.chapter == '默认章节')) {
      out = out.copyWith(chapter: inheritedChapter.trim());
    }
    if (inheritedType != null &&
        out.type == QuestionType.thinking &&
        !inheritedType.isObjective) {
      out = out.copyWith(type: inheritedType);
    }
    return out;
  }

  /// Lenient JSON decoder handling strict JSON, JSONL/NDJSON, JS wrappers,
  /// comments, trailing commas, iOS smart quotes (`“` `”`), raw newlines in strings,
  /// and single-quoted Python/JS dicts.
  static (dynamic, String?) _lenientJsonDecode(String input) {
    var s = input.trim();
    if (s.isEmpty) return (null, '内容为空');

    // 1. Fast path: standard strict JSON
    try {
      return (jsonDecode(s), null);
    } catch (_) {
      // Continue to smart repair stages
    }

    // 2. Strip JS assignment wrapper e.g. `export default [...]` or `const bank = {...};`
    s = s
        .replaceFirst(
          RegExp(r'^(?:export\s+default|(?:const|let|var)\s+\w+\s*=)\s*'),
          '',
        )
        .replaceFirst(RegExp(r';\s*$'), '')
        .trim();

    // Extract outermost `[...]` or `{...}` if extra surrounding prose exists
    if (!s.startsWith('{') && !s.startsWith('[')) {
      final firstBrace = s.indexOf('{');
      final firstBracket = s.indexOf('[');
      int start = -1;
      if (firstBrace >= 0 && firstBracket >= 0) {
        start = firstBrace < firstBracket ? firstBrace : firstBracket;
      } else if (firstBrace >= 0) {
        start = firstBrace;
      } else if (firstBracket >= 0) {
        start = firstBracket;
      }
      if (start >= 0) {
        final closeChar = s[start] == '[' ? ']' : '}';
        final end = s.lastIndexOf(closeChar);
        if (end > start) {
          s = s.substring(start, end + 1).trim();
          try {
            return (jsonDecode(s), null);
          } catch (_) {}
        }
      }
    }

    // 3. JSONL / NDJSON (one JSON object per line) or concatenated `{...}\n{...}`
    final nonEmptyLines = s
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('//') && !l.startsWith('#'))
        .toList();
    if (nonEmptyLines.length >= 2 &&
        nonEmptyLines.every(
          (l) =>
              l.startsWith('{') &&
              (l.endsWith('}') || l.endsWith('},')),
        )) {
      final items = <dynamic>[];
      var allOk = true;
      for (final line in nonEmptyLines) {
        final cleanLine = line.endsWith(',')
            ? line.substring(0, line.length - 1).trim()
            : line;
        final (obj, _) = _decodeRepairedSingleJson(cleanLine);
        if (obj != null) {
          items.add(obj);
        } else {
          allOk = false;
          break;
        }
      }
      if (allOk && items.isNotEmpty) {
        return (items, null);
      }
    }

    // 4. Repair JSONC comments, iOS smart quotes, trailing commas & raw string newlines
    return _decodeRepairedSingleJson(s);
  }

  static (dynamic, String?) _decodeRepairedSingleJson(String raw) {
    try {
      return (jsonDecode(raw), null);
    } catch (_) {}

    // Normalize iOS Smart Quotes (`“` `”` -> `"` when used as JSON delimiters)
    var candidate = raw;
    if (!candidate.contains('"') &&
        (candidate.contains('“') || candidate.contains('”'))) {
      candidate = candidate.replaceAll('“', '"').replaceAll('”', '"');
    } else if (RegExp(r'[\{\[,\s][“”][^“”"]+[“”]\s*:').hasMatch(candidate)) {
      candidate = candidate.replaceAll('“', '"').replaceAll('”', '"');
    }
    // Full-width colons/commas outside strings when someone typed JSON with Chinese IME
    candidate = _repairJsonTokens(candidate);

    try {
      return (jsonDecode(candidate), null);
    } catch (firstErr) {
      // Fallback for single-quoted Python/JS dicts `[{'question': '...', 'answer': '...'}]`
      if (candidate.contains("'")) {
        final singleConverted = _convertSingleQuotedJson(candidate);
        final repairedSingle = _repairJsonTokens(singleConverted);
        try {
          return (jsonDecode(repairedSingle), null);
        } catch (_) {}
      }
      return (null, firstErr.toString());
    }
  }

  /// Strips `//` and `/* */` comments outside strings, escapes raw newlines/tabs
  /// inside double-quoted strings, and removes trailing commas before `}` or `]`.
  static String _repairJsonTokens(String src) {
    final buf = StringBuffer();
    var inString = false;
    var i = 0;

    while (i < src.length) {
      final ch = src[i];

      if (inString) {
        if (ch == r'\') {
          if (i + 1 < src.length) {
            buf.write(ch);
            buf.write(src[i + 1]);
            i += 2;
            continue;
          }
        } else if (ch == '"') {
          inString = false;
          buf.write(ch);
          i++;
          continue;
        } else if (ch == '\n') {
          buf.write(r'\n');
          i++;
          continue;
        } else if (ch == '\t') {
          buf.write(r'\t');
          i++;
          continue;
        }
        buf.write(ch);
        i++;
        continue;
      }

      // Outside string: strip comments
      if (ch == '/' && i + 1 < src.length) {
        if (src[i + 1] == '/') {
          i += 2;
          while (i < src.length && src[i] != '\n') {
            i++;
          }
          continue;
        } else if (src[i + 1] == '*') {
          i += 2;
          while (i + 1 < src.length && !(src[i] == '*' && src[i + 1] == '/')) {
            i++;
          }
          i += 2;
          continue;
        }
      }

      if (ch == '"') {
        inString = true;
        buf.write(ch);
        i++;
        continue;
      }

      // Python True/False/None tokens outside strings
      if (src.startsWith('True', i) && _isTokenBoundary(src, i - 1, i + 4)) {
        buf.write('true');
        i += 4;
        continue;
      }
      if (src.startsWith('False', i) && _isTokenBoundary(src, i - 1, i + 5)) {
        buf.write('false');
        i += 5;
        continue;
      }
      if (src.startsWith('None', i) && _isTokenBoundary(src, i - 1, i + 4)) {
        buf.write('null');
        i += 4;
        continue;
      }

      buf.write(ch);
      i++;
    }

    // Remove trailing commas before `}` or `]` (loop handles nested `}, ], }`)
    var out = buf.toString();
    final trailingCommaRe = RegExp(r',\s*([\}\]])');
    while (trailingCommaRe.hasMatch(out)) {
      out = out.replaceAllMapped(trailingCommaRe, (m) => m.group(1)!);
    }
    return out;
  }

  static bool _isTokenBoundary(String s, int before, int after) {
    final okBefore =
        before < 0 || !RegExp(r'[A-Za-z0-9_]').hasMatch(s[before]);
    final okAfter =
        after >= s.length || !RegExp(r'[A-Za-z0-9_]').hasMatch(s[after]);
    return okBefore && okAfter;
  }

  static String _convertSingleQuotedJson(String src) {
    final buf = StringBuffer();
    var inSingle = false;
    var inDouble = false;
    var i = 0;

    while (i < src.length) {
      final ch = src[i];
      if (inDouble) {
        if (ch == r'\' && i + 1 < src.length) {
          buf.write(ch);
          buf.write(src[i + 1]);
          i += 2;
          continue;
        }
        if (ch == '"') inDouble = false;
        buf.write(ch);
        i++;
        continue;
      }
      if (inSingle) {
        if (ch == r'\' && i + 1 < src.length) {
          final next = src[i + 1];
          if (next == "'") {
            buf.write("'");
          } else {
            buf.write(ch);
            buf.write(next);
          }
          i += 2;
          continue;
        }
        if (ch == '"') {
          buf.write(r'\"');
          i++;
          continue;
        }
        if (ch == "'") {
          inSingle = false;
          buf.write('"');
          i++;
          continue;
        }
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == '"') {
        inDouble = true;
        buf.write(ch);
      } else if (ch == "'" || ch == '‘' || ch == '’') {
        inSingle = true;
        buf.write('"');
      } else {
        buf.write(ch);
      }
      i++;
    }
    return buf.toString();
  }

  /// Detects Pandas `orient='split'` (`{"columns": [...], "data": [[...]]}`)
  /// or `{"headers": [...], "rows": [[...]]}`.
  static List<Map<String, dynamic>>? _tryTransposeSplitTableJson(
    Map<String, dynamic> map,
  ) {
    final cols = map['columns'] ?? map['headers'] ?? map['fields'];
    final rows = map['data'] ?? map['rows'] ?? map['values'];
    if (cols is List &&
        cols.isNotEmpty &&
        rows is List &&
        rows.isNotEmpty &&
        rows.every((r) => r is List)) {
      final colNames = cols.map((c) => c.toString().trim()).toList();
      final result = <Map<String, dynamic>>[];
      for (final r in rows.cast<List>()) {
        final item = <String, dynamic>{};
        for (var i = 0; i < colNames.length && i < r.length; i++) {
          item[colNames[i]] = r[i];
        }
        result.add(item);
      }
      return result;
    }
    return null;
  }

  /// Detects Pandas default `df.to_json()` (`orient='columns'`):
  /// `{ "题目": {"0": "...", "1": "..."}, "答案": {"0": "...", "1": "..."} }`
  /// or `{ "题目": ["...", "..."], "答案": ["...", "..."] }`.
  static List<Map<String, dynamic>>? _tryTransposeColumnarJson(
    Map<String, dynamic> map,
  ) {
    if (map.length < 2) return null;
    final normKeys = map.keys.map(_normalizeJsonKey).toSet();
    final hasStemCol = normKeys.any(_primaryStemAliases.contains);
    if (!hasStemCol) return null;

    // Variant A: Each column is a Map of rowIndex -> cellValue
    if (map.values.every((v) => v is Map)) {
      final rowIds = <String>{};
      for (final v in map.values.cast<Map>()) {
        for (final rk in v.keys) {
          rowIds.add(rk.toString());
        }
      }
      if (rowIds.isEmpty) return null;
      final orderedRowIds = rowIds.toList();
      final rows = <Map<String, dynamic>>[];
      for (final rid in orderedRowIds) {
        final row = <String, dynamic>{};
        for (final entry in map.entries) {
          final colMap = entry.value as Map;
          row[entry.key] = colMap[rid] ?? colMap[int.tryParse(rid)];
        }
        rows.add(row);
      }
      return rows;
    }

    // Variant B: Each column is a List of equal length (and not a single question!)
    if (map.values.every((v) => v is List)) {
      final lengths = map.values.cast<List>().map((l) => l.length).toSet();
      if (lengths.length == 1 && lengths.first >= 1) {
        final count = lengths.first;
        // Make sure values inside the stem column are Strings, not nested Question Maps
        final firstList = map.values.first as List;
        if (firstList.isNotEmpty && firstList.first is Map) return null;
        final rows = <Map<String, dynamic>>[];
        for (var i = 0; i < count; i++) {
          final row = <String, dynamic>{};
          for (final entry in map.entries) {
            row[entry.key] = (entry.value as List)[i];
          }
          rows.add(row);
        }
        return rows;
      }
    }

    return null;
  }

  static String _normalizeJsonKey(String key) {
    return key
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_\-\.]+'), '');
  }

  static const Set<String> _containerChildKeys = {
    'deck',
    'decks',
    'questions',
    'questionlist',
    'items',
    'data',
    'list',
    'records',
    'rows',
    'cards',
    'flashcards',
    'problems',
    'quizzes',
    'exercises',
    'results',
    'result',
    'payload',
    'chapters',
    'sections',
    'units',
    'modules',
    'parts',
    'groups',
    'papers',
    'subjects',
    'bank',
    '题库',
    '题目列表',
    '试题列表',
    '数据',
    '列表',
    '章节',
    '章节列表',
    '大题',
    '题型列表',
  };

  static const Set<String> _primaryStemAliases = {
    'stem',
    'question',
    'questiontext',
    'questiontitle',
    'questionstem',
    'questioncontent',
    'questionbody',
    'q',
    'prompt',
    'problem',
    'ask',
    'query',
    'front',
    'cardfront',
    'term',
    'word',
    'keyword',
    'concept',
    'topic',
    'subject',
    'heading',
    '题干',
    '题目',
    '题目内容',
    '题面',
    '试题',
    '问题',
    '问',
    '设问',
    '考点',
    '名词',
    '词条',
    '正面',
    '卡片正面',
    'timu',
    'tigan',
    'wenti',
    'shiti',
  };

  static const List<String> _secondaryStemAliases = [
    'title',
    'content',
    'text',
    'body',
    'name',
    '标题',
    '名称',
    '内容',
    'description',
    'desc',
  ];

  static const List<String> _chapterAliases = [
    'chapter',
    'chaptername',
    'chaptertitle',
    'section',
    'sectionname',
    'unit',
    'module',
    'lesson',
    'part',
    'tag',
    'category',
    'course',
    '章节',
    '所属章节',
    '章节名称',
    '章',
    '节',
    '单元',
    '模块',
    '篇',
    '分类',
    '科目',
    'zhangjie',
  ];

  static const List<String> _typeAliases = [
    'type',
    'questiontype',
    'qtype',
    'kind',
    'typename',
    'categorytype',
    'mode',
    'style',
    '题型',
    '题目类型',
    '试题类型',
    '类型',
    'tixing',
  ];

  static const List<String> _optionsListAliases = [
    'options',
    'option',
    'choices',
    'choice',
    'candidates',
    'optionlist',
    'choicelist',
    'selects',
    'selections',
    'items',
    '选项',
    '候选项',
    '备选项',
    '选项列表',
    '选项内容',
    'xuanxiang',
  ];

  static const List<String> _correctAnswerAliases = [
    'correctoptionlabels',
    'correctoptions',
    'correctoption',
    'correct',
    'correctanswer',
    'rightanswer',
    'trueanswer',
    'right',
    'answerkey',
    'key',
    '正确答案',
    '标准答案',
    'zhengquedaan',
  ];

  static const List<String> _answerTextAliases = [
    'answertext',
    'answer',
    'ans',
    'a',
    'referenceanswer',
    'refanswer',
    'standardanswer',
    'stdanswer',
    'solution',
    'reply',
    'response',
    'back',
    'cardback',
    'definition',
    'meaning',
    'result',
    'output',
    'target',
    '答案',
    '参考答案',
    '答案内容',
    '回答',
    '解答',
    '答',
    '背面',
    '卡片背面',
    '释义',
    '解释',
    'daan',
    'cankaodaan',
  ];

  static const List<String> _answerPointsAliases = [
    'answerpoints',
    'points',
    'keypoints',
    'bullets',
    'subpoints',
    'steps',
    '要点',
    '答案要点',
    '得分点',
    '分点',
    '采分点',
    '核心要点',
  ];

  static const List<String> _blankAnswersAliases = [
    'blankanswers',
    'blanks',
    'blank',
    'fillanswers',
    'fillblanks',
    '填空答案',
    '答案数组',
    '填空题答案',
    '空位答案',
  ];

  static const List<String> _explanationAliases = [
    'explanation',
    'analysis',
    'parse',
    'detail',
    'reason',
    'rationale',
    'hint',
    'comment',
    'remark',
    'mnemonic',
    'tip',
    'summary',
    '解析',
    '答案解析',
    '试题解析',
    '题目解析',
    '详解',
    '说明',
    '分析',
    '提示',
    '助记',
    '口诀',
    '记忆口诀',
    '备注',
    'jiexi',
  ];

  static bool _isGenericContainerKey(String rawKey) {
    final norm = _normalizeJsonKey(rawKey);
    return _containerChildKeys.contains(norm) ||
        _containerChildKeys.contains(rawKey.trim());
  }

  static bool _isMetadataOnlyKey(String normKey) {
    const meta = {
      'id',
      'uid',
      'uuid',
      'code',
      'status',
      'msg',
      'message',
      'version',
      'total',
      'count',
      'page',
      'pagesize',
      'createdat',
      'updatedat',
      'timestamp',
    };
    return meta.contains(normKey);
  }

  static QuestionType? _tryParseStrictQuestionTypeKey(String raw) {
    final s = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), '');
    if (s.isEmpty) return null;
    if ({
      '单选题',
      '单选',
      '选择题',
      'single',
      'singlechoice',
      'radio',
    }.contains(s)) {
      return QuestionType.singleChoice;
    }
    if ({
      '多选题',
      '多选',
      '不定项',
      '不定项选择题',
      'multi',
      'multiple',
      'multiplechoice',
      'multichoice',
      'checkbox',
    }.contains(s)) {
      return QuestionType.multipleChoice;
    }
    if ({
      '判断题',
      '判断',
      '是非题',
      '是非',
      'truefalse',
      'tf',
      'bool',
      'boolean',
      'judge',
    }.contains(s)) {
      return QuestionType.trueFalse;
    }
    if ({'填空题', '填空', 'fill', 'fillblank', 'blank', 'cloze'}.contains(s)) {
      return QuestionType.fillBlank;
    }
    if ({
      '解答题',
      '解答',
      '计算题',
      '计算',
      '案例分析题',
      '案例分析',
      '案例题',
      '综合题',
      '综合',
      '分析题',
      '论述题',
      '论述',
      '大题',
      '应用题',
      'essay',
      'solution',
      'calculation',
      'longanswer',
    }.contains(s)) {
      return QuestionType.essay;
    }
    if ({
      '名词解释',
      '名词',
      '概念题',
      '术语',
      'term',
      'termdefinition',
      'definition',
    }.contains(s)) {
      return QuestionType.termDefinition;
    }
    if ({'思考题', '思考', 'thinking', 'reflection'}.contains(s)) {
      return QuestionType.thinking;
    }
    if ({
      '简答题',
      '简答',
      '问答题',
      '问答',
      '主观题',
      'shortanswer',
      'qa',
      'subjective',
    }.contains(s)) {
      return QuestionType.shortAnswer;
    }
    return null;
  }

  static QuestionType? _extractExplicitTypeFromRaw(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final strict = _tryParseStrictQuestionTypeKey(raw);
    if (strict != null) return strict;
    // Common numeric question type codes in Chinese exam databases
    switch (raw.trim()) {
      case '1':
        return QuestionType.singleChoice;
      case '2':
        return QuestionType.multipleChoice;
      case '3':
        return QuestionType.trueFalse;
      case '4':
        return QuestionType.fillBlank;
      case '5':
        return QuestionType.shortAnswer;
      case '6':
        return QuestionType.essay;
    }
    return QuestionType.fromString(raw);
  }

  /// Returns true when [map] is a wrapper/container (Deck, Chapter, API response,
  /// or Category Dictionary) rather than an individual Question item.
  static bool _isContainerMap(Map<String, dynamic> map) {
    final normMap = <String, dynamic>{};
    for (final e in map.entries) {
      normMap[_normalizeJsonKey(e.key)] = e.value;
    }

    // If it explicitly has a primary stem field (`stem`, `question`, `题目`, `题干`...)
    // AND no nested `questions`/`chapters` list, it is a single Question!
    final hasPrimaryStem = normMap.entries.any(
      (e) =>
          _primaryStemAliases.contains(e.key) &&
          e.value is String &&
          (e.value as String).trim().isNotEmpty,
    );

    // Check if it owns a known child collection key (`questions`, `chapters`, `data`, `list`, `题库`...)
    for (final e in map.entries) {
      final normK = _normalizeJsonKey(e.key);
      if ((_containerChildKeys.contains(normK) ||
              _containerChildKeys.contains(e.key.trim())) &&
          (e.value is List || e.value is Map)) {
        // Beware: a question object can have `"items"` as options!
        // Don't treat `"items"` as a deck container if `hasPrimaryStem` is true!
        if (hasPrimaryStem &&
            (normK == 'items' || normK == 'results' || normK == 'data')) {
          continue;
        }
        return true;
      }
    }

    if (hasPrimaryStem) return false;

    // Check if all/most values are Lists or Maps (e.g. `{"第一章": [...], "第二章": [...]}` or `{"单选题": [...]}`)
    final collectionValues = map.values
        .where((v) => v is List || v is Map)
        .length;
    if (collectionValues >= 1 &&
        !normMap.keys.any(_answerTextAliases.contains) &&
        !normMap.keys.any(_correctAnswerAliases.contains)) {
      return true;
    }

    return false;
  }

  static String? _extractContainerChapterName(Map<String, dynamic> map) {
    // Only extract chapter title from a chapter-level container (not root deck title)
    if (map.keys.any((k) => _normalizeJsonKey(k) == 'chapters' || k == '章节')) {
      return null;
    }
    return _lookupMapString(map, const [
      'chapter',
      'chaptername',
      'chaptertitle',
      'section',
      'sectionname',
      '章节',
      '章节名称',
      '章',
    ]);
  }

  static dynamic _lookupMapValue(
    Map<String, dynamic> rawMap,
    Iterable<String> normalizedAliases,
  ) {
    // Build normalized index once per lookup
    final byNorm = <String, dynamic>{};
    for (final entry in rawMap.entries) {
      final nk = _normalizeJsonKey(entry.key);
      byNorm.putIfAbsent(nk, () => entry.value);
      // Also allow exact raw key match for Chinese keys
      byNorm.putIfAbsent(entry.key.trim().toLowerCase(), () => entry.value);
    }
    for (final alias in normalizedAliases) {
      final na = _normalizeJsonKey(alias);
      if (byNorm.containsKey(na) && byNorm[na] != null) {
        return byNorm[na];
      }
    }
    return null;
  }

  static String? _lookupMapString(
    Map<String, dynamic> rawMap,
    Iterable<String> aliases,
  ) {
    final v = _lookupMapValue(rawMap, aliases);
    if (v == null || v is List || v is Map) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static Question? _questionFromFlexibleJson(
    Map<String, dynamic> json, {
    required int index,
    required String defaultDeckId,
    String? inheritedChapter,
    QuestionType? inheritedType,
  }) {
    // 1. Resolve Stem (Primary aliases -> Secondary aliases -> Smart heuristic fallback)
    var stem =
        _lookupMapString(json, _primaryStemAliases) ??
        _lookupMapString(json, _secondaryStemAliases) ??
        '';

    // Smart Heuristic Fallback: if user's JSON has completely custom keys
    // (e.g. `{"col1": "制药过程事故有哪些特点？", "col2": "诱因多、发展快、影响广"}`),
    // pick the first non-metadata string value as stem and second as fallback answer!
    String? heuristicFallbackAnswer;
    if (stem.isEmpty) {
      final candidateStrings = <MapEntry<String, String>>[];
      for (final e in json.entries) {
        final nk = _normalizeJsonKey(e.key);
        if (_isMetadataOnlyKey(nk) ||
            _chapterAliases.map(_normalizeJsonKey).contains(nk) ||
            _typeAliases.map(_normalizeJsonKey).contains(nk) ||
            _explanationAliases.map(_normalizeJsonKey).contains(nk)) {
          continue;
        }
        if (e.value is String) {
          final sv = (e.value as String).trim();
          if (sv.isNotEmpty) {
            candidateStrings.add(MapEntry(nk, sv));
          }
        }
      }
      if (candidateStrings.isNotEmpty) {
        stem = candidateStrings.first.value;
        if (candidateStrings.length >= 2) {
          heuristicFallbackAnswer = candidateStrings[1].value;
        }
      }
    }

    if (stem.isEmpty) return null;

    // 2. Chapter & QuestionType
    final chapter =
        _lookupMapString(json, _chapterAliases) ??
        inheritedChapter ??
        '默认章节';
    final rawTypeStr = _lookupMapString(json, _typeAliases);
    final explicitType =
        _extractExplicitTypeFromRaw(rawTypeStr) ?? inheritedType;

    // 3. Parse Options from List<Map>, List<String>, Map, combined String, or optionA..H / 选项A..H
    final options = <QuestionOption>[];
    final inlineCorrectFromOptions = <String>[];

    dynamic rawOptions = _lookupMapValue(json, _optionsListAliases);
    // Also support `"answers"` when it is a List of 2+ option objects/strings AND there's another answer indicator or `isCorrect` flag
    if (rawOptions == null && json['answers'] is List) {
      final ansList = json['answers'] as List;
      final hasBoolFlag = ansList.any(
        (e) =>
            e is Map &&
            (e.containsKey('isCorrect') ||
                e.containsKey('correct') ||
                e.containsKey('is_correct') ||
                e.containsKey('right')),
      );
      final hasSeparateCorrect =
          _lookupMapValue(json, _correctAnswerAliases) != null;
      if (hasBoolFlag || (hasSeparateCorrect && ansList.length >= 2)) {
        rawOptions = ansList;
      }
    }

    const stdLabels = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];

    if (rawOptions is List) {
      for (var i = 0; i < rawOptions.length; i++) {
        final opt = rawOptions[i];
        final fallbackLabel = i < stdLabels.length ? stdLabels[i] : '${i + 1}';
        if (opt is Map) {
          final m = Map<String, dynamic>.from(
            opt.map((k, v) => MapEntry(k.toString(), v)),
          );
          String? label = _lookupMapString(m, const [
            'label',
            'key',
            'id',
            'code',
            'letter',
            'option',
            '选项',
            '标识',
          ]);
          String? text = _lookupMapString(m, const [
            'text',
            'content',
            'value',
            'title',
            'name',
            'body',
            'desc',
            '内容',
            '文本',
            '选项内容',
          ]);

          // Single-entry option map e.g. `{"A": "差示扫描量热仪"}`
          if ((text == null || text.isEmpty) && m.length == 1) {
            final onlyEntry = m.entries.first;
            if (RegExp(r'^[A-Ha-h1-8]$').hasMatch(onlyEntry.key.trim())) {
              label = onlyEntry.key.trim().toUpperCase();
              text = (onlyEntry.value ?? '').toString().trim();
            }
          }
          // Avoid using `option` as both label and text if `m` was `{"option": "选项内容", "isCorrect": true}`
          if (label != null &&
              label.length > 2 &&
              (text == null || text.isEmpty)) {
            text = label;
            label = fallbackLabel;
          }

          final resolvedLabel = (label == null || label.isEmpty)
              ? fallbackLabel
              : label.toUpperCase();
          if (text != null && text.isNotEmpty) {
            options.add(
              QuestionOption(
                label: resolvedLabel,
                text: _stripLeadingOptionLabel(text, resolvedLabel),
              ),
            );
            final isRight =
                m['isCorrect'] ??
                m['is_correct'] ??
                m['correct'] ??
                m['right'] ??
                m['isRight'] ??
                m['is_right'] ??
                m['是否正确答案'];
            if (isRight == true ||
                isRight == 1 ||
                isRight == 'true' ||
                isRight == '1') {
              inlineCorrectFromOptions.add(resolvedLabel);
            }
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
            options.add(QuestionOption(label: fallbackLabel, text: rawOptText));
          }
        }
      }
    } else if (rawOptions is Map) {
      for (final entry in rawOptions.entries) {
        final rawK = entry.key.toString().trim();
        final label = rawK.replaceAll(RegExp(r'^(?:option|opt|选项)_?', caseSensitive: false), '').toUpperCase();
        final text = (entry.value ?? '').toString().trim();
        if (label.isNotEmpty && text.isNotEmpty) {
          options.add(QuestionOption(label: label, text: text));
        }
      }
    } else if (rawOptions is String && rawOptions.trim().isNotEmpty) {
      options.addAll(_parseCombinedOptionsText(rawOptions));
    }

    // Individual option columns on the question object: `optionA`, `选项A`, `A`, `A选项`, `choice1`...
    if (options.isEmpty) {
      for (var i = 0; i < stdLabels.length; i++) {
        final label = stdLabels[i];
        // Note: only match bare `a` if `stem` wasn't `q` (since `{q: ..., a: ...}` uses `a` for Answer!)
        final hasBareQ = json.keys.any((k) => _normalizeJsonKey(k) == 'q');
        final hasOtherOpt = json.keys.any((k) {
          final nk = _normalizeJsonKey(k);
          return nk == 'b' || nk == 'optionb' || nk == '选项b';
        });
        final aliases = <String>[
          'option$label',
          'opt$label',
          'choice$label',
          '选项$label',
          '$label选项',
          'option${i + 1}',
          'opt${i + 1}',
          'choice${i + 1}',
          '选项${i + 1}',
          if (!hasBareQ || hasOtherOpt) label,
        ];
        final text = _lookupMapString(json, aliases);
        if (text != null && text.isNotEmpty) {
          options.add(
            QuestionOption(
              label: label,
              text: _stripLeadingOptionLabel(text, label),
            ),
          );
        }
      }
    }

    // 4. Parse Correct Option Labels / Answer Index / Raw Answer Text
    final rawCorrect = _lookupMapValue(json, _correctAnswerAliases);
    final rawAnsVal = _lookupMapValue(json, _answerTextAliases);

    var rawAnswerText = '';
    if (rawAnsVal is List) {
      rawAnswerText = rawAnsVal
          .map((e) => (e ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .join('\n');
    } else if (rawAnsVal is bool) {
      rawAnswerText = rawAnsVal ? '正确' : '错误';
    } else if (rawAnsVal != null && rawAnsVal is! Map) {
      rawAnswerText = rawAnsVal.toString().trim();
    }
    if (rawAnswerText.isEmpty && heuristicFallbackAnswer != null) {
      rawAnswerText = heuristicFallbackAnswer;
    }

    final parsedCorrectLabels = <String>[...inlineCorrectFromOptions];

    // Check explicit 0-based index keys (`answerIndex`, `correctIndex`, `rightIndex`)
    final rawZeroBasedIdx = _lookupMapValue(json, const [
      'answerindex',
      'correctindex',
      'rightindex',
      'correctoptionindex',
    ]);
    if (rawZeroBasedIdx != null && options.isNotEmpty) {
      final indices = rawZeroBasedIdx is List
          ? rawZeroBasedIdx
          : [rawZeroBasedIdx];
      for (final idxVal in indices) {
        final idx = idxVal is int ? idxVal : int.tryParse('$idxVal');
        if (idx != null && idx >= 0 && idx < options.length) {
          parsedCorrectLabels.add(options[idx].label);
        }
      }
    }

    void collectCorrectFromDynamic(dynamic val) {
      if (val == null) return;
      if (val is bool) {
        if (rawAnswerText.isEmpty) {
          rawAnswerText = val ? '正确' : '错误';
        }
        return;
      }
      if (val is int && options.isNotEmpty) {
        if (val >= 0 && val < options.length) {
          // If 0, unambiguously 0-based (`0 -> A`)
          if (val == 0) {
            parsedCorrectLabels.add(options[0].label);
            return;
          }
        }
      }
      if (val is List) {
        for (final item in val) {
          collectCorrectFromDynamic(item);
        }
        return;
      }
      final s = val.toString().trim();
      if (s.isEmpty) return;
      parsedCorrectLabels.addAll(_extractOptionLettersOrTokens(s, options));
      if (rawAnswerText.isEmpty) {
        rawAnswerText = s;
      }
    }

    collectCorrectFromDynamic(rawCorrect);

    // 5. Parse Structured AnswerPoints (`answerPoints` / `points` / `要点` / `分点`)
    final rawPoints = _lookupMapValue(json, _answerPointsAliases);
    final answerPoints = <AnswerPoint>[];
    if (rawPoints is List) {
      for (var i = 0; i < rawPoints.length; i++) {
        final p = rawPoints[i];
        if (p is Map) {
          final m = Map<String, dynamic>.from(
            p.map((k, v) => MapEntry(k.toString(), v)),
          );
          final pTitle =
              _lookupMapString(m, const [
                'title',
                'heading',
                'point',
                'name',
                'key',
                'label',
                '标题',
                '要点',
                '小标题',
                '名称',
              ]) ??
              '';
          final pDetail =
              _lookupMapString(m, const [
                'detail',
                'content',
                'text',
                'description',
                'body',
                'value',
                'explanation',
                '内容',
                '详情',
                '阐述',
                '说明',
              ]) ??
              '';
          if (pTitle.isNotEmpty && pDetail.isNotEmpty) {
            answerPoints.add(AnswerPoint(title: pTitle, detail: pDetail));
          } else if (pDetail.isNotEmpty) {
            answerPoints.add(
              AnswerPoint(title: '要点 ${i + 1}', detail: pDetail),
            );
          } else if (pTitle.isNotEmpty && m.length == 1) {
            answerPoints.add(
              AnswerPoint(title: '要点 ${i + 1}', detail: pTitle),
            );
          } else if (m.length == 1) {
            final only = m.entries.first;
            answerPoints.add(
              AnswerPoint(
                title: only.key.trim(),
                detail: (only.value ?? '').toString().trim(),
              ),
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
    } else if (rawPoints is Map) {
      for (final e in rawPoints.entries) {
        final t = e.key.toString().trim();
        final d = (e.value ?? '').toString().trim();
        if (t.isNotEmpty && d.isNotEmpty) {
          answerPoints.add(AnswerPoint(title: t, detail: d));
        }
      }
    }

    // 5b. Parse Fill-in-the-Blank Answers (`blankAnswers` / `blanks` / `填空答案` / `答案数组`)
    final rawBlanksVal = _lookupMapValue(json, _blankAnswersAliases);
    final explicitBlankAnswers = <String>[];
    if (rawBlanksVal is List) {
      for (final item in rawBlanksVal) {
        final s = (item ?? '').toString().trim();
        if (s.isNotEmpty) explicitBlankAnswers.add(s);
      }
    } else if (rawBlanksVal is String && rawBlanksVal.trim().isNotEmpty) {
      explicitBlankAnswers.addAll(
        Question.parseBlankAnswersFromText(rawBlanksVal),
      );
    }

    // 6. Explanation (`explanation` / `analysis` / `解析` / `详解`)
    final explanation = _lookupMapString(json, _explanationAliases) ?? '';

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
      explicitBlankAnswers: explicitBlankAnswers,
      rawAnswerText: rawAnswerText,
      explicitAnswerPoints: answerPoints,
      explanation: explanation,
    );

    // Preserve study metadata when round-tripping full StudyDeck JSON backups
    final rawLastOpts = (json['lastUserOptions'] as List?) ?? const [];
    return baseNormalized.copyWith(
      userNote:
          _lookupMapString(json, const ['usernote', 'note', '笔记', '个人笔记']) ??
          '',
      sourceUrl:
          _lookupMapString(json, const ['sourceurl', 'url', 'link', '来源链接']) ??
          '',
      isFavorite: json['isFavorite'] == true || json['favorite'] == true,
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
        r'^(?:单选|多选|判断|填空|解答|计算|案例|综合|分析|论述|简答|思考|名词)',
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
    // Support inline multi-options like `A. xx  B. yy  C. zz` or `A: xx; B: yy`
    final inlineSplitter = RegExp(
      r'(?:^|[\n|;；]|\s{2,})[\(\（]?([A-Ha-h])[\)\）\.\、:：]\s*',
    );
    final matches = inlineSplitter.allMatches(raw).toList();
    if (matches.length >= 2) {
      final opts = <QuestionOption>[];
      for (var i = 0; i < matches.length; i++) {
        final label = matches[i].group(1)!.toUpperCase();
        final start = matches[i].end;
        final end =
            (i + 1 < matches.length) ? matches[i + 1].start : raw.length;
        final txt = raw
            .substring(start, end)
            .replaceAll(RegExp(r'[;；|]\s*$'), '')
            .trim();
        if (txt.isNotEmpty) {
          opts.add(QuestionOption(label: label, text: txt));
        }
      }
      if (opts.length >= 2) return opts;
    }

    final lines = raw
        .split(RegExp(r'[\n|;；]'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final result = <QuestionOption>[];
    const labels = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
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
  // 3. TXT / Word / Markdown Smart Rule Parser
  // ---------------------------------------------------------------------------

  static final RegExp _chapterPattern = RegExp(
    r'^(?:#{1,4}\s*)?\*{0,2}(第\s*[0-9一二三四五六七八九十百零]+\s*[章节篇单元讲部分课](?:[\s：:、.\-—]+.*)?)\*{0,2}$',
  );

  static final RegExp _mdHeadingPattern = RegExp(r'^(#{1,3})\s+(.+)$');

  static final RegExp _metaBlockquotePattern = RegExp(
    r'^>\s*(分类|简介|副标题|说明)\s*[：:]\s*(.+)$',
  );

  static final RegExp _horizontalRulePattern = RegExp(
    r'^(?:\-{3,}|\*{3,}|_{3,})$',
  );

  static final RegExp _answerHeaderPattern = RegExp(
    r'^(?:\*{0,2})(?:【(?:参考|标准|正确)?答案】|\[(?:参考|标准|正确)?答案\]|(?:参考|标准|正确)?答案|答|Answer)(?:\*{0,2})\s*[：:]?\s*(.*)$',
    caseSensitive: false,
  );

  static final RegExp _explanationHeaderPattern = RegExp(
    r'^(?:\*{0,2})(?:【(?:答案)?解析】|\[(?:答案)?解析\]|(?:答案)?解析|详解|说明|提示|记忆口诀|Explanation)(?:\*{0,2})\s*[：:]\s*(.*)$',
    caseSensitive: false,
  );

  static const String _typeKeywordGroup =
      r'单选题|多选题|判断题|是非题|填空题|解答题|计算题|案例分析题|案例分析|案例题|综合题|分析题|论述题|简答题|问答题|思考题|名词解释|单选|多选|判断|填空|解答|计算|综合|论述|简答|思考';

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
    QuestionType? sectionDefaultType;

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

      // 1b. Word exam paper major section heading (`一、单选题`, `二、多选题（每题2分）`, `三、简答题`)
      final sectionTypeMatch = RegExp(
        '^(?:#{1,4}\\s*)?[一二三四五六七八九十]+[、\\.\\s]\\s*($_typeKeywordGroup|选择题)(?:[（\\(].*[\\)）])?\\s*\$',
      ).firstMatch(trimmed);
      if (sectionTypeMatch != null) {
        flushCurrent();
        sectionDefaultType = QuestionType.fromString(
          sectionTypeMatch.group(1)!,
        );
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
          final headingAsType = _tryParseStrictQuestionTypeKey(headingBody);
          if (headingAsType != null) {
            sectionDefaultType = headingAsType;
            prevLineWasBlank = true;
            continue;
          }
          if (hashes == '#' &&
              suggestedTitle == null &&
              drafts.isEmpty &&
              currentChapter == '默认章节') {
            suggestedTitle = headingBody;
            currentChapter = headingBody;
            h1WasProvisionalChapter = true;
          } else {
            if (h1WasProvisionalChapter && drafts.isEmpty) {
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
            h1WasProvisionalChapter = false;
          }
          final draft = _DraftQuestion(
            chapter: currentChapter,
            explicitType: qStart.explicitType ?? sectionDefaultType,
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
        final draft = _DraftQuestion(
          chapter: currentChapter,
          explicitType: sectionDefaultType,
        );
        final cleanedStem = _extractInlineParenAnswer(trimmed, draft);
        draft.stemLines.add(cleanedStem);
        current = draft;
        section = _ParseSection.stem;
        prevLineWasBlank = false;
        continue;
      }

      // 8. Append line to active section (or start first unnumbered question)
      if (current == null) {
        final draft = _DraftQuestion(
          chapter: currentChapter,
          explicitType: sectionDefaultType,
        );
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

    // Pattern 1: Leading type badge: `【单选题】1. xxx` or `[思考题] xxx`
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

    // Pattern 2: Number + type badge: `1. [思考题] xxx`, `18、【单选题】xxx`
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

    // Pattern 4: Numbered line `1. xxx`, `18、xxx`, `2) xxx`, `（1）xxx`
    final p4 = RegExp(
      r'^(?:(\d+)[\.\、\)]|[\(\（](\d+)[\)\）])\s*(.+)$',
    ).firstMatch(line);
    if (p4 != null) {
      var body = p4.group(3)!.trim();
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

    // Inline parenthesized answer on the numbered line itself e.g. `2. 下列正确的一项是（ B ）`
    if (RegExp(
      r'[\(\（]\s*(?:[A-Fa-f]{1,6}|对|错|正确|错误|√|×)\s*[\)\）]',
    ).hasMatch(candidate.stem)) {
      return true;
    }

    if (currentSection == _ParseSection.answer ||
        currentSection == _ParseSection.explanation) {
      if (prevLineWasBlank &&
          (candidate.stem.endsWith('？') ||
              candidate.stem.endsWith('?') ||
              candidate.stem.contains('____'))) {
        return true;
      }
      return false;
    }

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

    if (RegExp(r'^Answer\s*[：:]', caseSensitive: false).hasMatch(line)) {
      return const [];
    }

    final multiSplitter = RegExp(
      r'(?:^|\s{1,}|\t+)[\(\（]?([A-Fa-f])[\)\）\.\、:：]\s*',
    );
    // Only split single-line multi-options when separated by >=2 spaces/tabs OR starts at B/C/D after whitespace
    final spacedSplitter = RegExp(
      r'(?:^|\s{2,}|\t+)[\(\（]?([A-Fa-f])[\)\）\.\、:：]\s*',
    );
    var matches = spacedSplitter.allMatches(line).toList();
    if (matches.length < 2 &&
        RegExp(r'\s[B-Db-d][\.\、\)\）]').hasMatch(line)) {
      matches = multiSplitter.allMatches(line).toList();
    }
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

  static String _extractInlineParenAnswer(
    String stemLine,
    _DraftQuestion draft,
  ) {
    final parenMatch = RegExp(
      r'[\(\（]\s*([A-Fa-f]{1,6}|对|错|正确|错误|√|×|✓|✕|True|False)\s*[\)\）]',
      caseSensitive: false,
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
    List<String> explicitBlankAnswers = const [],
    required String rawAnswerText,
    required List<AnswerPoint> explicitAnswerPoints,
    required String explanation,
  }) {
    final cleanChapter = chapter.trim().isEmpty ? '默认章节' : chapter.trim();
    final cleanAnswerRaw = rawAnswerText
        .replaceFirst(
          RegExp(r'^(?:正确答案|标准答案|参考答案|标准填空答案|答案)\s*[：:]\s*'),
          '',
        )
        .trim();
    final cleanExplicitBlanks = explicitBlankAnswers
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final tfVerdictStrict = _parseTrueFalseVerdict(cleanAnswerRaw);
    final hasTrueFalseOptions = options.length == 2 &&
        _parseTrueFalseVerdict(options[0].text) != null &&
        _parseTrueFalseVerdict(options[1].text) != null;
    final hasBlankPlaceholder = Question.blankPlaceholderPattern.hasMatch(stem);

    // 1. Determine QuestionType
    QuestionType resolvedType;
    if (explicitType != null) {
      resolvedType = explicitType;
    } else if (cleanExplicitBlanks.isNotEmpty && options.isEmpty) {
      resolvedType = QuestionType.fillBlank;
    } else if ((options.isEmpty && tfVerdictStrict != null) ||
        hasTrueFalseOptions) {
      resolvedType = QuestionType.trueFalse;
    } else if (options.isNotEmpty) {
      final candidateLabels = explicitCorrectLabels.isNotEmpty
          ? explicitCorrectLabels
          : _extractOptionLettersOrTokens(cleanAnswerRaw, options);
      resolvedType = candidateLabels.length > 1
          ? QuestionType.multipleChoice
          : QuestionType.singleChoice;
    } else if (hasBlankPlaceholder &&
        cleanAnswerRaw.isNotEmpty &&
        explicitAnswerPoints.isEmpty) {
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
        final first = explicitCorrectLabels.first.trim().toUpperCase();
        final strictV = _parseTrueFalseVerdict(first);
        if (strictV != null) {
          correctLabels = [
            _findTrueFalseOptionLabel(normalizedOptions, strictV),
          ];
        } else if (normalizedOptions.any((o) => o.label.toUpperCase() == first)) {
          correctLabels = [first];
        } else {
          final looseV = _parseTrueFalseVerdict(first, allowNumericAndAB: true);
          if (looseV != null) {
            correctLabels = [
              _findTrueFalseOptionLabel(normalizedOptions, looseV),
            ];
          }
        }
      }
      if (correctLabels.isEmpty && tfVerdictStrict != null) {
        correctLabels = [
          _findTrueFalseOptionLabel(normalizedOptions, tfVerdictStrict),
        ];
      }
      if (correctLabels.isEmpty) {
        final upperAns = cleanAnswerRaw.toUpperCase();
        if (normalizedOptions.any((o) => o.label.toUpperCase() == upperAns)) {
          correctLabels = [upperAns];
        } else {
          final looseVerdict = _parseTrueFalseVerdict(
            cleanAnswerRaw,
            allowNumericAndAB: true,
          );
          if (looseVerdict != null) {
            correctLabels = [
              _findTrueFalseOptionLabel(normalizedOptions, looseVerdict),
            ];
          }
        }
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

    if (resolvedType == QuestionType.fillBlank) {
      final resolvedBlanks = cleanExplicitBlanks.isNotEmpty
          ? cleanExplicitBlanks
          : Question.parseBlankAnswersFromText(
              cleanAnswerRaw,
              answerPoints: explicitAnswerPoints,
            );
      final formattedBlankAnswer = resolvedBlanks.length >= 2
          ? [
              for (var i = 0; i < resolvedBlanks.length; i++)
                '第 ${i + 1} 空：${resolvedBlanks[i]}',
            ].join('\n')
          : (resolvedBlanks.length == 1
                ? resolvedBlanks.first
                : cleanAnswerRaw);

      return Question(
        id: id,
        deckId: deckId,
        chapter: cleanChapter,
        orderIndex: orderIndex,
        type: QuestionType.fillBlank,
        stem: stem,
        options: const [],
        correctOptionLabels: const [],
        blankAnswers: resolvedBlanks,
        answerText: formattedBlankAnswer,
        answerPoints: const [],
        explanation: explanation,
      );
    }

    if (resolvedType.isObjective) {
      correctLabels = explicitCorrectLabels.isNotEmpty
          ? _dedupeUpperLabels(explicitCorrectLabels)
          : _extractOptionLettersOrTokens(cleanAnswerRaw, normalizedOptions);

      // Upgrade singleChoice -> multipleChoice if multiple correct options exist
      if (resolvedType == QuestionType.singleChoice &&
          correctLabels.length > 1) {
        resolvedType = QuestionType.multipleChoice;
      }

      // If marked objective (e.g. singleChoice) yet has zero options and long prose answer,
      // gracefully treat as shortAnswer so user can still memorize & review the full answer!
      if (normalizedOptions.isEmpty &&
          correctLabels.isEmpty &&
          cleanAnswerRaw.length > 8) {
        resolvedType = QuestionType.shortAnswer;
      } else {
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

  static List<AnswerPoint> extractAnswerPoints(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    final direct = Question.parsePointsFromText(trimmed);
    if (direct.isNotEmpty) return direct;

    if (trimmed.contains('；') || trimmed.contains(';')) {
      final semiParts = trimmed
          .split(
            RegExp(
              r'[；;]\s*(?=\n|\d+[\.\、\)]|[①②③④⑤⑥⑦⑧⑨⑩]|\([0-9一二三四五六]+\)|[^\n；;]{2,16}[：:])',
            ),
          )
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (semiParts.length >= 2) {
        final rejoined = semiParts.join('\n');
        final fromSemi = Question.parsePointsFromText(rejoined);
        if (fromSemi.isNotEmpty) return fromSemi;
      }
    }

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
      if (line.endsWith('：') || line.endsWith(':')) {
        continue;
      }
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

  static bool? _parseTrueFalseVerdict(
    String raw, {
    bool allowNumericAndAB = false,
  }) {
    final s = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^[\(\（\[\【]|[\)\）\]\】。\.]$'), '')
        .trim();
    if ({'对', '正确', '√', '✓', '✔', 'true', 't', 'yes', 'y', '是'}.contains(s)) {
      return true;
    }
    if ({
      '错',
      '错误',
      '×',
      '✕',
      '✖',
      '✗',
      'x',
      'false',
      'f',
      'no',
      'n',
      '否',
    }.contains(s)) {
      return false;
    }
    if (s == 'a（正确）' || s == 'a(正确)') return true;
    if (s == 'b（错误）' || s == 'b(错误)') return false;
    if (allowNumericAndAB) {
      if (s == '1' || s == 'a') return true;
      if (s == '0' || s == 'b') return false;
    }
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

    // Match 1-based numeric string ("1".."6") when options exist with A..F labels
    if (options.isNotEmpty && RegExp(r'^[1-8]$').hasMatch(stripped)) {
      final oneBased = int.parse(stripped) - 1;
      if (oneBased >= 0 && oneBased < options.length) {
        return [options[oneBased].label.toUpperCase()];
      }
    }

    // Match exact option text if user wrote the full text of the correct option
    for (final opt in options) {
      if (opt.text.trim() == stripped) {
        return [opt.label.toUpperCase()];
      }
    }

    final leadMatch = RegExp(r'^([A-Fa-f])(?:[\s\(\（\.\、]|$)').firstMatch(
      stripped,
    );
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
    buffer.writeln(
      '# ${deck.title.trim().isEmpty ? '未命名题库' : deck.title.trim()}',
    );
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
        for (final opt in q.effectiveOptions) {
          buffer.writeln('${opt.label}. ${opt.text}');
        }
        final label = q.correctOptionLabels.isNotEmpty
            ? q.correctOptionLabels.first
            : (q.trueFalseCorrectValue != null
                  ? (q.trueFalseCorrectValue! ? 'A' : 'B')
                  : q.answerText.trim());
        buffer.writeln('答案：$label');
      } else if (q.type == QuestionType.fillBlank) {
        final blanks = q.effectiveBlankAnswers;
        if (blanks.length >= 2) {
          buffer.writeln('参考答案：');
          for (var bIdx = 0; bIdx < blanks.length; bIdx++) {
            buffer.writeln('第 ${bIdx + 1} 空：${blanks[bIdx]}');
          }
        } else if (blanks.length == 1) {
          buffer.writeln('答案：${blanks.first}');
        } else if (q.answerText.trim().isNotEmpty) {
          buffer.writeln('答案：${q.answerText.trim()}');
        } else {
          buffer.writeln('答案：暂无参考答案');
        }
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
          final hasMultilineDetail = points.any(
            (p) => p.detail.contains('\n'),
          );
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
