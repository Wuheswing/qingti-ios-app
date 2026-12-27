import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qingti_app/data/sample_decks.dart';
import 'package:qingti_app/models/app_settings.dart';
import 'package:qingti_app/models/deck.dart';
import 'package:qingti_app/models/question.dart';
import 'package:qingti_app/screens/import_screen.dart';
import 'package:qingti_app/services/ai_generator_service.dart';
import 'package:qingti_app/services/import_service.dart';
import 'package:qingti_app/state/app_state.dart';
import 'package:qingti_app/theme/app_theme.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  group('ImportService - TXT / Markdown 智能解析', () {
    test('精准识别章节标题、多种题型标注、自动推断题型及分点参考答案 (AnswerPoint)', () {
      const rawContent = '''
# 制药安全复习总题库
> 分类：专业课程

第1章 绪论

1. [思考题] 制药过程事故可体现出哪些特点？
参考答案：
1. 诱因多：多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。
2. 发展快：反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。
3. 影响广：毒物和污染物可随空气、水体扩散，危及人员和周边环境。
解析：记忆口诀「诱因多、发展快、影响广」。

18、【单选题】制药工业中，间歇式反应最突出的安全风险是？
A. 水电消耗恒定
B、人工频繁投料与非稳态热积累
(C) 连续稳态运行
（D）常温水相稀释
答案：B
说明：间歇釜式操作人工介入频繁。

## 第二章 反应热风险评估

2. 制药过程本质安全设计包括哪些原则？（未标明题型，按多字母答案自动推断多选）
A. 最小化
B. 替代
C. 缓和
D. 简化
答案：ABCD

3. 只要配备了安全阀就无需评估最大绝热温升。
答案：×
解析：安全阀是被动减轻措施，产气过快时可能泄放不及。

Q: 为什么小试安全的工艺放大后可能发生热失控？
答：
比表面积下降
反应釜体积按立方增长而换热面积按平方增长。

传质混合滞后
放大后搅拌不均易导致局部过热与物料热累积。
''';

      final result = ImportService.parseQuestions(rawContent);
      expect(result.detectedFormat, ImportFormat.txtOrMarkdown);
      expect(result.suggestedTitle, '制药安全复习总题库');
      expect(result.suggestedCategory, '专业课程');
      expect(result.questions.length, 5);
      expect(result.chapters, ['第1章 绪论', '第二章 反应热风险评估']);

      // Question 1: 思考题 + 分点 AnswerPoint (确保答案内的 1./2./3. 不会被误拆成新题！)
      final q1 = result.questions[0];
      expect(q1.chapter, '第1章 绪论');
      expect(q1.type, QuestionType.thinking);
      expect(q1.stem, '制药过程事故可体现出哪些特点？');
      expect(q1.effectiveAnswerPoints.length, 3);
      expect(q1.effectiveAnswerPoints[0].title, '诱因多');
      expect(q1.effectiveAnswerPoints[0].detail, contains('误投料'));
      expect(q1.effectiveAnswerPoints[1].title, '发展快');
      expect(q1.effectiveAnswerPoints[2].title, '影响广');
      expect(q1.explanation, contains('诱因多、发展快、影响广'));

      // Question 2: 单选题 + 多种选项前缀 A. / B、 / (C) / （D）
      final q2 = result.questions[1];
      expect(q2.type, QuestionType.singleChoice);
      expect(q2.options.length, 4);
      expect(q2.options.map((o) => o.label).toList(), ['A', 'B', 'C', 'D']);
      expect(q2.correctOptionLabels, ['B']);
      expect(q2.checkObjectiveAnswer(['b']), isTrue);

      // Question 3: 未标注题型 + 多字母答案 -> 自动判为多选题
      final q3 = result.questions[2];
      expect(q3.chapter, '第二章 反应热风险评估');
      expect(q3.type, QuestionType.multipleChoice);
      expect(q3.correctOptionLabels, ['A', 'B', 'C', 'D']);

      // Question 4: 未标注题型 + 答案 "×" -> 自动判为判断题并补全 A=正确/B=错误
      final q4 = result.questions[3];
      expect(q4.type, QuestionType.trueFalse);
      expect(q4.options.length, 2);
      expect(q4.correctOptionLabels, ['B']);

      // Question 5: Q:/答：多段标题块解析为 AnswerPoint
      final q5 = result.questions[4];
      expect(q5.type, QuestionType.thinking);
      expect(q5.effectiveAnswerPoints.length, 2);
      expect(q5.effectiveAnswerPoints[0].title, '比表面积下降');
      expect(q5.effectiveAnswerPoints[1].title, '传质混合滞后');
    });
  });

  group('ImportService - CSV & JSON 解析', () {
    test('CSV 解析兼容 UTF-8 BOM、多列中文表头及双列简表', () {
      const csvWithBom =
          '\uFEFF章节,题型,题干,选项A,选项B,选项C,选项D,答案,解析\n'
          '第一章,单选题,DSC 主要用于测定什么？,分解放热起始温度与分解焓,旋光度,折光率,溶解度,A,微量热筛查核心仪器\n'
          '第一章,多选题,防静电核心措施有哪些？,限制管道流速,液下管浸没进料,法兰跨接接地与氮封,绝缘塑料桶敞口接料,"A,B,C",严禁高位喷溅\n'
          '第二章,思考题,简述 LOPA 的核心作用。,,,,,"1. 半定量风险评估：连接定性 HAZOP 与定量 QRA；2. 确定 SIL 等级：科学计算安全仪表等级。",保护层分析\n';

      final parsed = ImportService.parseQuestions(
        csvWithBom,
        fileName: 'safety_questions.csv',
      );
      expect(parsed.detectedFormat, ImportFormat.csv);
      expect(parsed.suggestedTitle, 'safety_questions');
      expect(parsed.questions.length, 3);

      expect(parsed.questions[0].type, QuestionType.singleChoice);
      expect(parsed.questions[0].correctOptionLabels, ['A']);

      expect(parsed.questions[1].type, QuestionType.multipleChoice);
      expect(parsed.questions[1].correctOptionLabels, ['A', 'B', 'C']);

      final q3 = parsed.questions[2];
      expect(q3.type, QuestionType.thinking);
      expect(q3.effectiveAnswerPoints.length, 2);
      expect(q3.effectiveAnswerPoints[0].title, '半定量风险评估');
      expect(q3.effectiveAnswerPoints[1].title, '确定 SIL 等级');

      // 双列 CSV：`题目,答案`
      const twoColCsv =
          '题目,答案\n'
          '氮气吹扫后的反应釜进入前无需测氧。,错\n'
          '什么是 MTSR？,"核心定义：冷却失效时体系能达到的最高合成温度；工程意义：判断是否触发二次分解的关键阈值"\n';
      final twoColParsed = ImportService.parseQuestions(twoColCsv);
      expect(twoColParsed.detectedFormat, ImportFormat.csv);
      expect(twoColParsed.questions.length, 2);
      expect(twoColParsed.questions[0].type, QuestionType.trueFalse);
      expect(twoColParsed.questions[0].correctOptionLabels, ['B']);
      expect(twoColParsed.questions[1].effectiveAnswerPoints.length, 2);
    });

    test('JSON 解析兼容灵活字段别名题目数组与完整 StudyDeck 对象', () {
      const flexibleArrayJson = '''
[
  {
    "question": "制药过程事故有哪些特点？",
    "chapter": "第 1 章",
    "type": "思考题",
    "points": [
      {"title": "诱因多", "detail": "多品种间歇生产易误投料"},
      {"title": "发展快", "detail": "失控温压骤升"},
      {"title": "影响广", "detail": "毒物扩散污染环境"}
    ]
  },
  {
    "title": "下列哪些属于粉尘爆炸要素？",
    "options": ["A. 可燃粉尘与氧气", "B. 点火源", "C. 悬浮粉尘云", "D. 受限空间"],
    "correct": "ABCD",
    "explanation": "粉尘爆炸五边形"
  }
]
''';

      final res = ImportService.parseQuestions(flexibleArrayJson);
      expect(res.detectedFormat, ImportFormat.json);
      expect(res.questions.length, 2);
      expect(res.questions[0].type, QuestionType.thinking);
      expect(res.questions[0].effectiveAnswerPoints.length, 3);
      expect(res.questions[1].type, QuestionType.multipleChoice);
      expect(res.questions[1].options.length, 4);
      expect(res.questions[1].correctOptionLabels, ['A', 'B', 'C', 'D']);
    });

    test('JSON 全兼容引擎：支持中文键名、嵌套章节、题型字典、API包装、Pandas列式、iOS弯引号、尾逗号与JSONL', () {
      // 1. 中文字段 + 嵌套章节 + 字符串选项 + 尾随逗号 + 注释
      const chineseNestedJson = '''
{
  // 课程题库导出
  "title": "制药安全期末题库",
  "章节": [
    {
      "章节名称": "第一章 绪论",
      "题目列表": [
        {
          "题型": "单选题",
          "题目": "间歇反应最突出的风险是？",
          "选项": "A. 水电恒定\\nB. 频繁投料与热积累\\nC. 连续无切换\\nD. 水相稀释",
          "答案": "B",
          "解析": "间歇生产频繁切换",
        },
        {
          "题型": "思考题",
          "题干": "制药过程事故有哪些特点？",
          "参考答案": "诱因多：多品种间歇生产易误投料\\n发展快：反应失控温压骤升\\n影响广：毒物扩散危及环境",
        },
      ],
    }
  ],
}
''';
      final r1 = ImportService.parseQuestions(chineseNestedJson);
      expect(r1.detectedFormat, ImportFormat.json);
      expect(r1.suggestedTitle, '制药安全期末题库');
      expect(r1.questions.length, 2);
      expect(r1.questions[0].chapter, '第一章 绪论');
      expect(r1.questions[0].type, QuestionType.singleChoice);
      expect(r1.questions[0].options.length, 4);
      expect(r1.questions[0].correctOptionLabels, ['B']);
      expect(r1.questions[1].effectiveAnswerPoints.length, 3);

      // 2. 按题型分组的字典 + 单键选项 {"A": "..."} + isCorrect 布尔标记
      const groupedByTypeJson = '''
{
  "单选题": [
    {
      "q": "微量热筛查仪器是？",
      "choices": [
        {"text": "DSC", "isCorrect": true},
        {"text": "旋光仪", "isCorrect": false}
      ]
    }
  ],
  "多选题": [
    {
      "problem": "本质安全原则包括？",
      "options": [{"A": "最小化"}, {"B": "替代"}, {"C": "缓和"}],
      "rightAnswer": ["A", "B", "C"]
    }
  ]
}
''';
      final r2 = ImportService.parseQuestions(groupedByTypeJson);
      expect(r2.questions.length, 2);
      expect(r2.questions[0].type, QuestionType.singleChoice);
      expect(r2.questions[0].correctOptionLabels, ['A']);
      expect(r2.questions[1].type, QuestionType.multipleChoice);
      expect(r2.questions[1].correctOptionLabels, ['A', 'B', 'C']);

      // 3. Pandas df.to_json() 默认列式 orient='columns'
      const pandasColumnsJson = '''
{
  "题目": {"0": "氮气无毒因此进釜前不用测氧。", "1": "什么是MTSR？"},
  "答案": {"0": "错", "1": "冷却失效时目标反应绝热最高温度"}
}
''';
      final r3 = ImportService.parseQuestions(pandasColumnsJson);
      expect(r3.questions.length, 2);
      expect(r3.questions[0].type, QuestionType.trueFalse);
      expect(r3.questions[0].correctOptionLabels, ['B']);

      // 4. iOS 智能弯引号 “ ” + API 包装 {code: 200, data: {records: [...]}}
      const iosSmartQuotesApiJson =
          '{“code”: 200, “data”: {“records”: [{“front”: “HAZOP引导词公式”, “back”: “引导词 + 工艺参数 = 偏差”}]}}';
      final r4 = ImportService.parseQuestions(iosSmartQuotesApiJson);
      expect(r4.detectedFormat, ImportFormat.json);
      expect(r4.questions.length, 1);
      expect(r4.questions.first.stem, 'HAZOP引导词公式');
      expect(r4.questions.first.answerText, contains('偏差'));

      // 5. JSONL + GBK 字节编码的 .json 文件
      const gbkJsonStr =
          '{"问题":"微反应器适合强放热工艺吗？","回答":"对"}\n'
          '{"问题":"LOPA的作用是什么？","回答":"半定量风险评估与确定SIL等级"}';
      final gbkBytes = Uint8List.fromList(gbk.encode(gbkJsonStr));
      final decodedGbk = ImportService.extractTextFromBytes(
        gbkBytes,
        fileName: 'gbk_bank.json',
      );
      final r5 = ImportService.parseQuestions(
        decodedGbk,
        fileName: 'gbk_bank.json',
      );
      expect(r5.detectedFormat, ImportFormat.json);
      expect(r5.questions.length, 2);
      expect(r5.questions[0].type, QuestionType.trueFalse);
      expect(r5.questions[0].correctOptionLabels, ['A']);
    });

    test('Word (.docx / .doc) 文档解析：支持标题样式、Word 自动编号与表格题库直接导入', () {
      const stylesXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:style w:type="paragraph" w:styleId="a1">
    <w:name w:val="heading 1"/>
  </w:style>
</w:styles>''';

      const numberingXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:abstractNum w:abstractNumId="0">
    <w:lvl w:ilvl="0">
      <w:start w:val="1"/>
      <w:numFmt w:val="decimal"/>
      <w:lvlText w:val="%1."/>
    </w:lvl>
  </w:abstractNum>
  <w:abstractNum w:abstractNumId="1">
    <w:lvl w:ilvl="0">
      <w:start w:val="1"/>
      <w:numFmt w:val="upperLetter"/>
      <w:lvlText w:val="%1."/>
    </w:lvl>
  </w:abstractNum>
  <w:num w:numId="10"><w:abstractNumId w:val="0"/></w:num>
  <w:num w:numId="20"><w:abstractNumId w:val="1"/></w:num>
</w:numbering>''';

      const documentXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr><w:pStyle w:val="a1"/></w:pPr>
      <w:r><w:t>第一章 制药安全绪论</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="10"/></w:numPr></w:pPr>
      <w:r><w:t>[单选题] 测定分解焓的常用热分析仪器是？</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="20"/></w:numPr></w:pPr>
      <w:r><w:t>差示扫描量热仪（DSC）</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="20"/></w:numPr></w:pPr>
      <w:r><w:t>旋光仪</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:t>答案：A</w:t></w:r>
    </w:p>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:t>题型</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>题干</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>答案</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>思考题</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>制药过程事故可体现出哪些特点？</w:t></w:r></w:p></w:tc>
        <w:tc>
          <w:p><w:r><w:t>诱因多：多品种间歇生产易误投料</w:t></w:r></w:p>
          <w:p><w:r><w:t>发展快：反应失控导致温压骤升</w:t></w:r></w:p>
          <w:p><w:r><w:t>影响广：毒物扩散危及人员和环境</w:t></w:r></w:p>
        </w:tc>
      </w:tr>
    </w:tbl>
  </w:body>
</w:document>''';

      final archive = Archive()
        ..addFile(ArchiveFile.string('word/styles.xml', stylesXml))
        ..addFile(ArchiveFile.string('word/numbering.xml', numberingXml))
        ..addFile(ArchiveFile.string('word/document.xml', documentXml));
      final docxBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final extracted = ImportService.extractDocumentFromBytes(
        docxBytes,
        fileName: '期末复习题库.docx',
      );
      expect(extracted.extension, 'docx');

      final parsedDocx = ImportService.parseQuestions(
        extracted.text,
        fileName: '期末复习题库.docx',
      );
      expect(parsedDocx.questions.length, 2);
      expect(parsedDocx.questions[0].chapter, '第一章 制药安全绪论');
      expect(parsedDocx.questions[0].type, QuestionType.singleChoice);
      expect(parsedDocx.questions[0].options.length, 2);
      expect(parsedDocx.questions[0].correctOptionLabels, ['A']);
      expect(parsedDocx.questions[1].type, QuestionType.thinking);
      expect(parsedDocx.questions[1].effectiveAnswerPoints.length, 3);

      // HTML 伪装的 .doc 试卷提取
      final htmlDocBytes = Uint8List.fromList(
        utf8.encode(
          '<html><body><h1>第1章</h1><p>1. [判断题] 氮气窒息风险极高。</p><p>答案：对</p></body></html>',
        ),
      );
      final extractedDoc = ImportService.extractDocumentFromBytes(
        htmlDocBytes,
        fileName: '网页导出试卷.doc',
      );
      final parsedDoc = ImportService.parseQuestions(extractedDoc.text);
      expect(parsedDoc.questions.length, 1);
      expect(parsedDoc.questions.first.type, QuestionType.trueFalse);
      expect(parsedDoc.questions.first.correctOptionLabels, ['A']);
    });
  });

  group('ImportService - PDF 字节流提取与导出无损往返', () {
    test('extractDocumentFromBytes 支持真实 PDF 字节提取与 UTF-8/BOM 文本解码', () {
      // Create an in-memory PDF via Syncfusion PdfDocument
      final pdf = PdfDocument();
      pdf.pages.add().graphics.drawString(
        'Chapter 1 Pharma Process Safety MTSR & TMRad',
        PdfStandardFont(PdfFontFamily.helvetica, 14),
        bounds: const Rect.fromLTWH(20, 20, 450, 40),
      );
      pdf.pages.add().graphics.drawString(
        'Chapter 2 Inherently Safer Design Principles',
        PdfStandardFont(PdfFontFamily.helvetica, 14),
        bounds: const Rect.fromLTWH(20, 20, 450, 40),
      );
      final pdfBytes = Uint8List.fromList(pdf.saveSync());
      pdf.dispose();

      final extractedPdf = ImportService.extractDocumentFromBytes(
        pdfBytes,
        fileName: 'lecture_notes.pdf',
      );
      expect(extractedPdf.extension, 'pdf');
      expect(extractedPdf.pageCount, 2);
      expect(extractedPdf.text, contains('Pharma Process Safety'));
      expect(extractedPdf.text, contains('Inherently Safer Design'));

      // UTF-8 with BOM bytes decoding
      final textBytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('第 1 章 绪论\n1. 测试题目'),
      ]);
      final decodedText = ImportService.extractTextFromBytes(
        textBytes,
        fileName: 'notes.md',
      );
      expect(decodedText, '第 1 章 绪论\n1. 测试题目');
    });

    test('JSON 与 Markdown 导出再导入实现 100% 无损往返 (Round-Trip)', () {
      final originalDeck = SampleDecks.buildPharmaSafetyDeck();

      // 1. JSON lossless round-trip
      final exportedJson = ImportService.exportDeckToJson(originalDeck);
      final reimportedFromJson = ImportService.parseQuestions(exportedJson);
      expect(reimportedFromJson.detectedFormat, ImportFormat.json);
      expect(reimportedFromJson.suggestedTitle, originalDeck.title);
      expect(reimportedFromJson.suggestedCategory, originalDeck.category);
      expect(
        reimportedFromJson.questions.length,
        originalDeck.questions.length,
      );
      for (var i = 0; i < originalDeck.questions.length; i++) {
        final orig = originalDeck.questions[i];
        final copy = reimportedFromJson.questions[i];
        expect(copy.type, orig.type);
        expect(copy.chapter, orig.chapter);
        expect(copy.stem, orig.stem);
        expect(copy.correctOptionLabels, orig.correctOptionLabels);
        expect(
          copy.effectiveAnswerPoints.length,
          orig.effectiveAnswerPoints.length,
        );
      }

      // 2. Markdown lossless round-trip
      final exportedMd = ImportService.exportDeckToMarkdown(originalDeck);
      final reimportedFromMd = ImportService.parseQuestions(exportedMd);
      expect(reimportedFromMd.detectedFormat, ImportFormat.txtOrMarkdown);
      expect(reimportedFromMd.suggestedTitle, originalDeck.title);
      expect(reimportedFromMd.suggestedCategory, originalDeck.category);
      expect(reimportedFromMd.questions.length, originalDeck.questions.length);

      // Check Question 18 (index 17) specifically matches the reference card!
      final q18Orig = originalDeck.questions[17];
      final q18Md = reimportedFromMd.questions[17];
      expect(q18Md.type, QuestionType.thinking);
      expect(q18Md.stem, q18Orig.stem);
      expect(q18Md.effectiveAnswerPoints.length, 3);
      expect(
        q18Md.effectiveAnswerPoints.map((p) => p.title).toList(),
        ['诱因多', '发展快', '影响广'],
      );
      expect(q18Md.explanation, q18Orig.explanation);
    });

    test('TXT / Markdown / CSV / JSON / Word 全面支持填空题(多空)、判断题(多写法)、解答题(分步)与无损往返', () {
      // 1. TXT / Markdown: 多空填空题、隐式空位填空题、多种判断题写法、多种解答题别名
      const richMd = '''
# 全题型兼容专项测试
> 分类：专业课程

## 第 1 章 核心测试

1. [填空题] HAZOP 分析中标准偏差公式为：________ + ________ = 偏差。
参考答案：
第 1 空：引导词|Guide Words
第 2 空：工艺参数
解析：引导词组合工艺参数推导偏差。

2. 反应热风险评估中，最大合成反应温度缩写为（  ），绝热诱导期缩写为（  ）。
答案：MTSR；TMRad

3. [判断题] 氮气吹扫后无需测氧即可入釜。
答案：0

4. [判断题] 微反应器可大幅减少在线危险物料持液量。
答案：T

5. [判断题] 安全阀可完全替代本质安全设计。
答案：False

6. [判断题] 工艺安全评估应贯穿全生命周期。
答案：是

7. [判断题] 物料绝热温升越大风险越低。
答案：B

8. [计算题] 已知 Tp=60℃，TD24=95℃，MTSR=115℃，请判定 Stoessel 风险等级并给出分步控制方案。
参考答案：
步骤 1：比较特征温度顺序 Tp < TD24 < MTSR。
步骤 2：因 MTSR 超过 TD24，判定为高危热失控风险等级。
结论：采用微通道连续流改造并配置独立紧急冷却联锁。
解析：紧扣特征温度排序。

9. 【案例分析题】分析某车间放大生产热失控原因。
参考答案：
步骤 1：比表面积下降导致移热能力不足。
结论：需优化换热并控制滴加速率。

10. [论述题] 论述本质安全设计四大策略。
参考答案：
步骤 1：最小化与替代减少源头危害。
结论：缓和与简化降低操作失误风险。
''';
      final parsedMd = ImportService.parseQuestions(richMd);
      expect(parsedMd.questions.length, 10);

      // Multi-blank explicit fillBlank
      final fb1 = parsedMd.questions[0];
      expect(fb1.type, QuestionType.fillBlank);
      expect(fb1.blankAnswers, ['引导词|Guide Words', '工艺参数']);
      expect(fb1.effectiveBlankAnswers, ['引导词|Guide Words', '工艺参数']);
      expect(fb1.checkFillBlankAllCorrect(['Guide Words', '工艺参数']), isTrue);

      // Implicit paren blank fillBlank (no explicit [填空题] tag)
      final fb2 = parsedMd.questions[1];
      expect(fb2.type, QuestionType.fillBlank);
      expect(fb2.blankAnswers, ['MTSR', 'TMRad']);

      // True/False variants: 0, T, False, 是, B (all auto-populated A=正确, B=错误)
      final tfExpectations = [false, true, false, true, false];
      for (var i = 0; i < tfExpectations.length; i++) {
        final tf = parsedMd.questions[2 + i];
        expect(tf.type, QuestionType.trueFalse);
        expect(tf.options.length, 2);
        expect(tf.options[0].text, '正确');
        expect(tf.options[1].text, '错误');
        expect(tf.trueFalseCorrectValue, tfExpectations[i]);
        expect(tf.correctOptionLabels, [tfExpectations[i] ? 'A' : 'B']);
      }

      // Essay aliases: 计算题, 案例分析题, 论述题 -> QuestionType.essay
      expect(parsedMd.questions[7].type, QuestionType.essay);
      expect(parsedMd.questions[7].effectiveAnswerPoints.length, 3);
      expect(parsedMd.questions[7].effectiveAnswerPoints.first.title, '步骤 1');
      expect(parsedMd.questions[8].type, QuestionType.essay);
      expect(parsedMd.questions[9].type, QuestionType.essay);

      // 2. Markdown & JSON Lossless Round-Trip for fillBlank + trueFalse + essay
      final now = DateTime(2026, 1, 1);
      final roundTripDeck = StudyDeck(
        id: 'rt_deck',
        title: '三新题型往返验证',
        subtitle: '填空判断解答无损测试',
        category: '专业课程',
        createdAt: now,
        updatedAt: now,
        questions: [fb1, fb2, parsedMd.questions[3], parsedMd.questions[4], parsedMd.questions[7]],
      );

      final exportedMd = ImportService.exportDeckToMarkdown(roundTripDeck);
      expect(exportedMd, contains('第 1 空：引导词|Guide Words'));
      expect(exportedMd, contains('第 2 空：工艺参数'));
      final reimportedMd = ImportService.parseQuestions(exportedMd);
      expect(reimportedMd.questions.length, roundTripDeck.questions.length);
      expect(reimportedMd.questions[0].type, QuestionType.fillBlank);
      expect(reimportedMd.questions[0].blankAnswers, ['引导词|Guide Words', '工艺参数']);
      expect(reimportedMd.questions[1].blankAnswers, ['MTSR', 'TMRad']);
      expect(reimportedMd.questions[2].type, QuestionType.trueFalse);
      expect(reimportedMd.questions[2].trueFalseCorrectValue, isTrue);
      expect(reimportedMd.questions[3].trueFalseCorrectValue, isFalse);
      expect(reimportedMd.questions[4].type, QuestionType.essay);
      expect(reimportedMd.questions[4].effectiveAnswerPoints.length, 3);

      final exportedJson = ImportService.exportDeckToJson(roundTripDeck);
      final reimportedJson = ImportService.parseQuestions(exportedJson);
      expect(reimportedJson.questions.length, roundTripDeck.questions.length);
      expect(reimportedJson.questions[0].blankAnswers, ['引导词|Guide Words', '工艺参数']);
      expect(reimportedJson.questions[4].type, QuestionType.essay);

      // 3. JSON flexible aliases for blankAnswers, trueFalse, essay
      const flexibleNewTypesJson = '''
[
  {
    "type": "fillBlank",
    "stem": "ESD 系统中，安全完整性等级英文缩写为 ________，保护层分析缩写为 ________。",
    "填空答案": ["SIL", "LOPA"]
  },
  {
    "type": "填空题",
    "stem": "反应釜冷却失效最高温度称为 ________，热分析仪缩写 ________。",
    "blanks": "MTSR；DSC"
  },
  {
    "type": "判断题",
    "stem": "绝热诱导期越短风险越高。",
    "answer": 1
  },
  {
    "type": "solution",
    "stem": "请分步说明热失控应急处置流程。",
    "answerPoints": [
      {"title": "步骤 1：切断进料", "detail": "立即关闭滴加阀并启动联锁。"},
      {"title": "结论：紧急冷却", "detail": "开启事故冷却水并视压力开启泄放。"}
    ]
  },
  {
    "type": "calculation",
    "stem": "计算某放热反应的绝热温升 ΔTad。",
    "answer": "步骤 1：代入反应焓与比热容公式。\\n结论：求得绝热温升值。"
  }
]
''';
      final parsedJson = ImportService.parseQuestions(flexibleNewTypesJson);
      expect(parsedJson.questions.length, 5);
      expect(parsedJson.questions[0].type, QuestionType.fillBlank);
      expect(parsedJson.questions[0].blankAnswers, ['SIL', 'LOPA']);
      expect(parsedJson.questions[1].type, QuestionType.fillBlank);
      expect(parsedJson.questions[1].blankAnswers, ['MTSR', 'DSC']);
      expect(parsedJson.questions[2].type, QuestionType.trueFalse);
      expect(parsedJson.questions[2].trueFalseCorrectValue, isTrue);
      expect(parsedJson.questions[2].options.length, 2);
      expect(parsedJson.questions[3].type, QuestionType.essay);
      expect(parsedJson.questions[3].effectiveAnswerPoints.length, 2);
      expect(parsedJson.questions[4].type, QuestionType.essay);

      // 4. Built-in Sample Templates (Markdown / CSV / JSON) all cover all 6 key types
      for (final template in [
        ImportService.sampleMarkdownTemplate,
        ImportService.sampleCsvTemplate,
        ImportService.sampleJsonTemplate,
      ]) {
        final parsedTemplate = ImportService.parseQuestions(template);
        final types = parsedTemplate.questions.map((q) => q.type).toSet();
        expect(types, containsAll([
          QuestionType.singleChoice,
          QuestionType.multipleChoice,
          QuestionType.trueFalse,
          QuestionType.fillBlank,
          QuestionType.essay,
          QuestionType.thinking,
        ]));
        final fb = parsedTemplate.questions
            .firstWhere((q) => q.type == QuestionType.fillBlank);
        expect(fb.effectiveBlankAnswers.length, greaterThanOrEqualTo(2));
        final essay = parsedTemplate.questions
            .firstWhere((q) => q.type == QuestionType.essay);
        expect(essay.effectiveAnswerPoints.length, greaterThanOrEqualTo(2));
      }

      // 5. Word (.docx) table with 填空题 / 判断题 / 解答题
      const docxXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:t>题型</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>题干</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>答案</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>填空题</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>HAZOP 偏差等于 ________ 加 ________。</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>引导词；工艺参数</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>判断题</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>微通道反应器持液量极小。</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>√</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>解答题</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>分步说明间歇反应热失控原因。</w:t></w:r></w:p></w:tc>
        <w:tc>
          <w:p><w:r><w:t>步骤 1：比表面积下降</w:t></w:r></w:p>
          <w:p><w:r><w:t>结论：放大需重新校核移热能力</w:t></w:r></w:p>
        </w:tc>
      </w:tr>
    </w:tbl>
  </w:body>
</w:document>''';
      final docxArchive = Archive()
        ..addFile(ArchiveFile.string('word/document.xml', docxXml));
      final docxBytes = Uint8List.fromList(ZipEncoder().encode(docxArchive));
      final extractedDocx = ImportService.extractDocumentFromBytes(
        docxBytes,
        fileName: 'new_types.docx',
      );
      final parsedDocx = ImportService.parseQuestions(extractedDocx.text);
      expect(parsedDocx.questions.length, 3);
      expect(parsedDocx.questions[0].type, QuestionType.fillBlank);
      expect(parsedDocx.questions[0].blankAnswers, ['引导词', '工艺参数']);
      expect(parsedDocx.questions[1].type, QuestionType.trueFalse);
      expect(parsedDocx.questions[1].trueFalseCorrectValue, isTrue);
      expect(parsedDocx.questions[2].type, QuestionType.essay);
      expect(parsedDocx.questions[2].effectiveAnswerPoints.length, 2);
    });
  });

  group('AiGeneratorService - 免 Key 本地规则提炼与 AI 接口解析', () {
    test('generateQuestionsOffline 免 Key 从讲义智能生成背诵题卡与客观刷题卡', () {
      final subjectiveCards = AiGeneratorService.generateQuestionsOffline(
        sourceText: AiGeneratorService.sampleLectureMaterial,
        count: 10,
        preference: QuestionPreference.subjectiveFocus,
      );
      expect(subjectiveCards, isNotEmpty);
      expect(
        subjectiveCards.any((q) => q.type == QuestionType.termDefinition),
        isTrue,
      );
      expect(
        subjectiveCards.any(
          (q) =>
              q.type == QuestionType.thinking ||
              q.type == QuestionType.shortAnswer,
        ),
        isTrue,
      );
      expect(
        subjectiveCards.every((q) => q.effectiveAnswerPoints.isNotEmpty),
        isTrue,
      );

      final mixedCards = AiGeneratorService.generateQuestionsOffline(
        sourceText: AiGeneratorService.sampleLectureMaterial,
        count: 10,
        preference: QuestionPreference.mixed,
      );
      expect(mixedCards, isNotEmpty);
      expect(mixedCards.any((q) => q.type.isObjective), isTrue);
      expect(mixedCards.any((q) => !q.type.isObjective), isTrue);
    });

    test('generateQuestionsWithAi 规范化 URL、剥离 Markdown 代码围栏与超长文本抽样', () async {
      expect(
        AiGeneratorService.normalizeChatCompletionsUrl(
          'https://api.deepseek.com/v1/',
        ),
        'https://api.deepseek.com/v1/chat/completions',
      );

      final longLecture = List.generate(
        600,
        (i) => '## 第 ${i + 1} 节 考点\n微通道反应器具有极高比表面积与传热速率，能显著降低热失控风险。',
      ).join('\n\n');
      final sampled = AiGeneratorService.sampleLongLectureText(
        longLecture,
        maxChars: 5000,
      );
      expect(sampled.length, lessThanOrEqualTo(5000));
      expect(sampled, contains('第 1 节'));

      final mockClient = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.deepseek.com/v1/chat/completions',
        );
        expect(request.headers['Authorization'], 'Bearer sk-test-key');

        const aiPayload = {
          'choices': [
            {
              'message': {
                'content': '''<think>先梳理讲义核心知识点</think>
```json
[
  {
    "chapter": "第 1 章 绪论",
    "type": "thinking",
    "stem": "为什么微通道反应器能提升强放热反应本质安全性？",
    "options": [],
    "correctOptionLabels": [],
    "answerPoints": [
      {"title": "持液量极小", "detail": "在线危险物料存量仅为传统釜的千分之一"},
      {"title": "传热效率极高", "detail": "比表面积大，反应放热可瞬时移走"}
    ],
    "explanation": "本质安全最小化原则典型应用"
  }
]
```''',
              },
            },
          ],
        };

        return http.Response.bytes(
          utf8.encode(jsonEncode(aiPayload)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final generated = await AiGeneratorService.generateQuestionsWithAi(
        sourceText: AiGeneratorService.sampleLectureMaterial,
        settings: const AppSettings(
          aiBaseUrl: 'https://api.deepseek.com/v1/',
          aiApiKey: 'sk-test-key',
          aiModel: 'deepseek-chat',
        ),
        count: 5,
        httpClient: mockClient,
      );

      expect(generated.length, 1);
      expect(generated.first.type, QuestionType.thinking);
      expect(generated.first.effectiveAnswerPoints.length, 2);
      expect(generated.first.effectiveAnswerPoints.first.title, '持液量极小');
    });

    test('generateQuestionsOffline 指定 selectedTypes={fillBlank, trueFalse, essay} 严格产出三类新题型', () {
      const targetTypes = {
        QuestionType.fillBlank,
        QuestionType.trueFalse,
        QuestionType.essay,
      };
      final cards = AiGeneratorService.generateQuestionsOffline(
        sourceText: AiGeneratorService.sampleLectureMaterial,
        count: 9,
        selectedTypes: targetTypes,
      );

      expect(cards.length, 9);
      // 严禁出现未勾选的选择题或其他题型
      expect(cards.every((q) => targetTypes.contains(q.type)), isTrue);
      expect(cards.any((q) => q.type.isChoice), isFalse);

      final fillBlanks = cards.where((q) => q.type == QuestionType.fillBlank).toList();
      final trueFalses = cards.where((q) => q.type == QuestionType.trueFalse).toList();
      final essays = cards.where((q) => q.type == QuestionType.essay).toList();

      expect(fillBlanks, isNotEmpty);
      expect(trueFalses, isNotEmpty);
      expect(essays, isNotEmpty);

      for (final fb in fillBlanks) {
        expect(fb.stem, contains('____'));
        expect(fb.blankAnswers, isNotEmpty);
        expect(fb.effectiveBlankAnswers, isNotEmpty);
        expect(fb.checkFillBlankAllCorrect(fb.blankAnswers), isTrue);
      }

      for (final tf in trueFalses) {
        expect(tf.options.length, 2);
        expect(tf.trueFalseCorrectValue, isNotNull);
        expect(tf.correctOptionLabels, hasLength(1));
      }

      for (final es in essays) {
        expect(es.answerPoints.length, greaterThanOrEqualTo(2));
        expect(es.answerPoints.first.title, startsWith('步骤 1'));
        expect(es.answerPoints.last.title, startsWith('结论'));
      }

      // 纯要点讲义（无名词术语块）也应同样支持生成填空、判断、解答三题型
      const bulletOnlyLecture = '''
## 反应釜放大控制要点
- 搅拌强化：采用高效多层搅拌桨显著降低局部过热风险。
- 控速滴加：通过半间歇控速滴加大幅减少未反应物料热累积。
- 独立冷却：配置应急冷却水源延长热失控安全裕度。
''';
      final bulletCards = AiGeneratorService.generateQuestionsOffline(
        sourceText: bulletOnlyLecture,
        count: 6,
        selectedTypes: targetTypes,
      );
      expect(bulletCards, isNotEmpty);
      expect(bulletCards.every((q) => targetTypes.contains(q.type)), isTrue);
      expect(bulletCards.any((q) => q.type == QuestionType.fillBlank), isTrue);
      expect(bulletCards.any((q) => q.type == QuestionType.trueFalse), isTrue);
      expect(bulletCards.any((q) => q.type == QuestionType.essay), isTrue);
    });

    test('generateQuestionsWithAi 正确传递 fillBlank/trueFalse/essay 命题指令并解析结果', () async {
      String? capturedSystemPrompt;
      String? capturedUserPrompt;

      final mockClient = MockClient((request) async {
        final bodyMap = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = bodyMap['messages'] as List;
        capturedSystemPrompt = messages[0]['content'] as String;
        capturedUserPrompt = messages[1]['content'] as String;

        const aiPayload = {
          'choices': [
            {
              'message': {
                'content': '''```json
[
  {
    "chapter": "第 1 章 制药工艺热安全",
    "type": "fillBlank",
    "stem": "反应热风险评估中，________ 表示冷却失效后的最高合成温度，________ 表示绝热诱导期。",
    "options": [],
    "correctOptionLabels": [],
    "blankAnswers": ["MTSR", "TMRad"],
    "answerText": "第 1 空：MTSR\\n第 2 空：TMRad",
    "explanation": "MTSR 与 TMRad 是 Stoessel 风险分级核心指标。"
  },
  {
    "chapter": "第 1 章 制药工艺热安全",
    "type": "trueFalse",
    "stem": "微通道连续流反应器持液量极小，适用于强放热反应的本质安全改造。",
    "options": [
      {"label": "A", "text": "正确"},
      {"label": "B", "text": "错误"}
    ],
    "correctOptionLabels": ["A"],
    "blankAnswers": [],
    "explanation": "符合本质安全最小化原则。"
  },
  {
    "chapter": "第 1 章 制药工艺热安全",
    "type": "essay",
    "stem": "请分步骤说明车间放大生产发生热失控的主要原因与防控结论。",
    "options": [],
    "correctOptionLabels": [],
    "blankAnswers": [],
    "answerPoints": [
      {"title": "步骤 1：比表面积下降", "detail": "体积按立方增长而换热面积按平方增长，移热能力骤降。"},
      {"title": "步骤 2：传质混合滞后", "detail": "搅拌不均导致局部过热与未反应物料累积。"},
      {"title": "结论：本质安全防控", "detail": "采用半间歇控速滴加或连续流工艺并校核移热裕度。"}
    ],
    "explanation": "按物理机制与防控结论分步作答。"
  }
]
```''',
              },
            },
          ],
        };

        return http.Response.bytes(
          utf8.encode(jsonEncode(aiPayload)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final generated = await AiGeneratorService.generateQuestionsWithAi(
        sourceText: AiGeneratorService.sampleLectureMaterial,
        settings: const AppSettings(
          aiBaseUrl: 'https://api.deepseek.com/v1',
          aiApiKey: 'sk-test-key',
          aiModel: 'deepseek-chat',
        ),
        count: 6,
        selectedTypes: const {
          QuestionType.fillBlank,
          QuestionType.trueFalse,
          QuestionType.essay,
        },
        httpClient: mockClient,
      );

      // Verify prompt includes full instructions & selected-type constraints
      expect(capturedSystemPrompt, contains('fillBlank'));
      expect(capturedSystemPrompt, contains('blankAnswers'));
      expect(capturedSystemPrompt, contains('trueFalse'));
      expect(capturedSystemPrompt, contains('essay'));
      expect(capturedSystemPrompt, contains('步骤 1'));
      expect(capturedUserPrompt, contains('填空题(fillBlank)'));
      expect(capturedUserPrompt, contains('判断题(trueFalse)'));
      expect(capturedUserPrompt, contains('解答题(essay)'));

      // Verify parsed results
      expect(generated.length, 3);
      expect(generated[0].type, QuestionType.fillBlank);
      expect(generated[0].blankAnswers, ['MTSR', 'TMRad']);
      expect(generated[1].type, QuestionType.trueFalse);
      expect(generated[1].trueFalseCorrectValue, isTrue);
      expect(generated[2].type, QuestionType.essay);
      expect(generated[2].effectiveAnswerPoints.length, 3);
      expect(generated[2].effectiveAnswerPoints.first.title, contains('步骤 1'));
    });
  });

  group('ImportScreen - iPhone & iPad 自适应 UI 渲染与交互冒烟测试', () {
    testWidgets('支持填入示例模板解析入库、讲义免 Key 制卡及 iPad 宽屏双栏无溢出', (tester) async {
      final appState = AppStateController()..initializeInMemory();

      // Test on iPad landscape size (1180 x 820)
      tester.view.physicalSize = const Size(1180, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: ImportScreen(appState: appState),
        ),
      );

      expect(find.text('导入资料与智能出题'), findsOneWidget);

      // Mode 1: Tap "填入示例格式模板" -> automatically parses 6 sample questions (covering all 6 types)
      await tester.tap(find.text('填入示例格式模板'));
      await tester.pumpAndSettle();

      expect(find.textContaining('共 6 题'), findsWidgets);
      expect(find.text('诱因多'), findsOneWidget);

      // Switch to Mode 2: 讲义出题
      await tester.tap(find.text('讲义出题'));
      await tester.pumpAndSettle();

      expect(find.text('包含题型（可多选）'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, '填空题'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, '判断题'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, '解答题'), findsOneWidget);

      final sampleLectureBtn = find.text('填入示例复习讲义');
      await tester.ensureVisible(sampleLectureBtn);
      await tester.pumpAndSettle();
      await tester.tap(sampleLectureBtn);
      await tester.pumpAndSettle();

      final offlineGenBtn = find.text('本地规则免 Key 快速制卡');
      await tester.ensureVisible(offlineGenBtn);
      await tester.pumpAndSettle();
      await tester.tap(offlineGenBtn);
      await tester.pumpAndSettle();

      expect(find.text('智能提炼预览'), findsOneWidget);

      // Switch to Mode 3: 导出备份
      await tester.tap(find.text('导出备份'));
      await tester.pumpAndSettle();
      expect(find.text('一键复制到剪贴板'), findsOneWidget);

      // Resize to iPhone portrait (390 x 844) and verify zero layout overflow
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
