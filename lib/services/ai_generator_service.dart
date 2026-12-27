import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/question.dart';
import 'import_service.dart';

enum QuestionPreference {
  subjectiveFocus(
    label: '思考简答背诵卡',
    shortLabel: '思考与简答为主',
    promptInstruction: '以思考题（thinking）、简答题（shortAnswer）和名词解释（termDefinition）为主，每道题必须拆解为 2~4 个结构化记忆要点（answerPoints: title + detail），适合高效背诵。',
  ),
  objectiveFocus(
    label: '客观选择刷题卡',
    shortLabel: '选择判断为主',
    promptInstruction: '以单选题（singleChoice）、多选题（multipleChoice）和判断题（trueFalse）为主，单选/多选提供 A/B/C/D 四个有区分度的选项，判断题提供 A=正确、B=错误，并附简明解析（explanation）。',
  ),
  mixed(
    label: '综合混合题型',
    shortLabel: '综合题型',
    promptInstruction: '均衡组合思考题/简答题/名词解释（约占 50%，带分点 answerPoints）与单选题/多选题/判断题（约占 50%，带选项与解析），兼顾背诵与刷题自测。',
  );

  final String label;
  final String shortLabel;
  final String promptInstruction;

  const QuestionPreference({
    required this.label,
    required this.shortLabel,
    required this.promptInstruction,
  });
}

class AiGenerationException implements Exception {
  final String message;
  const AiGenerationException(this.message);

  @override
  String toString() => message;
}

class _KnowledgeBlock {
  final String chapter;
  final String heading;
  final String? termName;
  final String? termDefinition;
  final List<AnswerPoint> points;
  final String rawSummary;

  const _KnowledgeBlock({
    required this.chapter,
    required this.heading,
    required this.points,
    required this.rawSummary,
    this.termName,
    this.termDefinition,
  });

  bool get isTerm => termName != null && termDefinition != null;
}

class AiGeneratorService {
  const AiGeneratorService._();

  static const List<int> supportedCounts = [5, 10, 15, 20];

  static const String sampleLectureMaterial = '''# 第 1 章 制药工艺热安全与事故防控讲义

## 1.1 核心概念与定义
最大合成反应温度（MTSR）：在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度，是判断失控合成反应是否会进一步触发二次分解反应的关键阈值。
绝热诱导期（TMRad）：在绝热条件下，失控分解反应从起始温度到达最大反应速率所需的时间，工业上常以 8 小时和 24 小时作为风险发生概率分级基准。
化学品安全技术说明书（SDS）：传递化学品理化特性、燃爆危险、健康危害、急救消防及泄漏处置信息的十六项标准化技术文件。

## 1.2 制药过程事故的典型特点
- 诱因多：多品种、小批量、间歇式生产和频繁切换容易引起误投料、混料和交叉污染。
- 发展快：放热反应一旦失控会导致体系温度与压力骤升，短时间内引发冲料泄漏、火灾或爆炸。
- 影响广：高活性药物粉尘、有毒溶剂和污染物可随空气与水体扩散，危及作业人员和周边生态环境。

## 1.3 本质安全设计（ISD）四大基本策略
1. 最小化（Minimize）：采用微通道连续流反应器替代大体积间歇釜，大幅减少在线危险物料持液量。
2. 替代（Substitute）：以水或高闪点低毒溶剂替代乙醚、苯等低闪点高毒溶剂。
3. 缓和（Moderate）：在更温和的温度、压力或稀释浓度下开展反应，降低失控能量释放速率。
4. 简化（Simplify）：消除冗余复杂的阀门管路切换点，增加防呆联锁减少人为误操作。

## 1.4 车间放大生产热失控的主要原因
比表面积下降：反应釜体积按立方增长而夹套换热面积仅按平方增长，单位体积移热能力显著下降。
传质混合滞后：放大后搅拌不均易造成局部过浓、局部过热或滴加物料未及时反应而形成热累积。
受热时间延长：车间升温、保温、蒸馏及出料耗时远长于实验室小试，易诱发热敏中间体副反应分解。
''';

  // ---------------------------------------------------------------------------
  // 1. AI Smart Question Generation (OpenAI / DeepSeek / Gemini Compatible)
  // ---------------------------------------------------------------------------

  static String normalizeChatCompletionsUrl(String rawBaseUrl) {
    var base = rawBaseUrl.trim();
    if (base.isEmpty) {
      base = AiProviderPreset.deepseek.defaultBaseUrl;
    }
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) {
      return base;
    }
    return '$base/chat/completions';
  }

  /// Smartly samples long lecture notes (> [maxChars]) across beginning, middle,
  /// and ending sections so context windows are never exceeded while preserving
  /// full-document chapter coverage.
  static String sampleLongLectureText(
    String sourceText, {
    int maxChars = 10000,
  }) {
    final cleaned = sourceText
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (cleaned.length <= maxChars) return cleaned;

    // Split by headings or double newlines into semantic paragraphs/sections
    final paragraphs = cleaned
        .split(RegExp(r'\n(?=#{1,4}\s|第\s*[0-9一二三四五六七八九十]+\s*[章节])|\n\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (paragraphs.length <= 2) {
      final sliceLen = (maxChars - 80) ~/ 3;
      final head = cleaned.substring(0, sliceLen);
      final midStart = (cleaned.length - sliceLen) ~/ 2;
      final mid = cleaned.substring(midStart, midStart + sliceLen);
      final tail = cleaned.substring(cleaned.length - sliceLen);
      return '$head\n\n[...中段讲义抽样...]\n\n$mid\n\n[...后段讲义抽样...]\n\n$tail';
    }

    // Evenly sample 6 buckets across all paragraphs, keeping chapter headers
    const bucketCount = 6;
    final budgetPerBucket = (maxChars - 150) ~/ bucketCount;
    final sampledParts = <String>[];
    String? latestChapterHeader;

    for (var b = 0; b < bucketCount; b++) {
      final startIdx = (b * paragraphs.length) ~/ bucketCount;
      final endIdx = ((b + 1) * paragraphs.length) ~/ bucketCount;
      if (startIdx >= paragraphs.length) break;

      final bucketBuf = StringBuffer();
      for (var i = startIdx; i < endIdx && i < paragraphs.length; i++) {
        final p = paragraphs[i];
        final firstLine = p.split('\n').first.trim();
        if (RegExp(
          r'^(?:#{1,3}\s|第\s*[0-9一二三四五六七八九十]+\s*[章节])',
        ).hasMatch(firstLine)) {
          latestChapterHeader = firstLine;
        }
        if (bucketBuf.isEmpty &&
            latestChapterHeader != null &&
            !p.startsWith(latestChapterHeader)) {
          bucketBuf.writeln(latestChapterHeader);
        }
        final remaining = budgetPerBucket - bucketBuf.length;
        if (remaining <= 0) break;
        if (p.length <= remaining) {
          bucketBuf.writeln(p);
          bucketBuf.writeln();
        } else if (remaining > 100) {
          bucketBuf.writeln('${p.substring(0, remaining)}…');
          break;
        }
      }

      final chunk = bucketBuf.toString().trim();
      if (chunk.isNotEmpty) {
        sampledParts.add(chunk);
      }
    }

    final joined = sampledParts.join('\n\n[...讲义分段抽样...]\n\n');
    return joined.length <= maxChars ? joined : joined.substring(0, maxChars);
  }

  /// Strips `<think>...</think>` reasoning blocks and Markdown ```json fences
  /// to extract a clean JSON array or object string.
  static String extractCleanJsonPayload(String rawResponse) {
    var text = rawResponse
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .trim();

    final fencedMatch = RegExp(
      r'```(?:json)?\s*([\s\S]*?)```',
      caseSensitive: false,
    ).firstMatch(text);
    if (fencedMatch != null) {
      text = fencedMatch.group(1)!.trim();
    }

    final firstBracket = text.indexOf('[');
    final lastBracket = text.lastIndexOf(']');
    final firstBrace = text.indexOf('{');
    final lastBrace = text.lastIndexOf('}');

    if (firstBracket >= 0 &&
        lastBracket > firstBracket &&
        (firstBrace < 0 || firstBracket < firstBrace)) {
      return text.substring(firstBracket, lastBracket + 1);
    }
    if (firstBrace >= 0 && lastBrace > firstBrace) {
      return text.substring(firstBrace, lastBrace + 1);
    }
    return text;
  }

  static Future<List<Question>> generateQuestionsWithAi({
    required String sourceText,
    required AppSettings settings,
    int count = 10,
    QuestionPreference preference = QuestionPreference.mixed,
    String deckId = 'ai_generated',
    String? defaultChapter,
    http.Client? httpClient,
  }) async {
    final trimmed = sourceText.trim();
    if (trimmed.isEmpty) {
      throw const AiGenerationException('请先上传讲义文件或粘贴复习笔记内容');
    }
    if (!settings.hasAiKey) {
      throw const AiGenerationException('尚未配置 AI API Key，请先填写密钥或使用免 Key 本地制卡');
    }

    final safeCount = count.clamp(1, 30);
    final sampledMaterial = sampleLongLectureText(trimmed, maxChars: 10000);
    final endpoint = Uri.parse(normalizeChatCompletionsUrl(settings.aiBaseUrl));
    final modelName = settings.aiModel.trim().isEmpty
        ? settings.aiPreset.defaultModel
        : settings.aiModel.trim();

    final systemPrompt = '''你是一位专业的高校课程与职业资格考试命题专家。请根据用户提供的复习讲义或课堂笔记，精准提炼核心考点并生成高质量中文复习题库。
你必须且只能输出合法的 JSON 数组（不要输出任何额外说明文字或 Markdown 解释），数组中每个题目对象的结构如下：
[
  {
    "chapter": "所属章节名称（可从讲义标题提取，无章节则填核心主题）",
    "type": "thinking | shortAnswer | termDefinition | singleChoice | multipleChoice | trueFalse",
    "stem": "清晰准确的题干内容",
    "options": [
      {"label": "A", "text": "选项内容"},
      {"label": "B", "text": "选项内容"}
    ],
    "correctOptionLabels": ["A"],
    "answerPoints": [
      {"title": "要点简明小标题（2~10字）", "detail": "该要点的完整专业阐述"}
    ],
    "answerText": "参考答案汇总文本",
    "explanation": "考点解析或助记口诀"
  }
]
命题规范：
1. 若为思考题(thinking)、简答题(shortAnswer)或名词解释(termDefinition)：options 与 correctOptionLabels 传空数组 []，且必须提供 2~4 个条理分明的 answerPoints（每个含精炼 title 小标题和完整 detail 阐述，便于护眼分点卡片背诵）！
2. 若为单选题(singleChoice)或多选题(multipleChoice)：提供 A/B/C/D 四个选项，correctOptionLabels 填正确字母数组（如 ["B"] 或 ["A","C","D"]）。
3. 若为判断题(trueFalse)：options 固定为 [{"label":"A","text":"正确"},{"label":"B","text":"错误"}]，correctOptionLabels 填 ["A"] 或 ["B"]。''';

    final userPrompt = '''请基于以下复习资料生成 $safeCount 道高质量题目。
题型偏好要求：${preference.promptInstruction}

【复习资料正文】
$sampledMaterial''';

    final client = httpClient ?? http.Client();
    final shouldCloseClient = httpClient == null;

    try {
      final response = await client
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer ${settings.aiApiKey.trim()}',
            },
            body: jsonEncode({
              'model': modelName,
              'temperature': 0.35,
              'messages': [
                {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': userPrompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 65));

      final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        var detail = '';
        try {
          final errJson = jsonDecode(bodyText);
          if (errJson is Map && errJson['error'] is Map) {
            detail = (errJson['error']['message'] ?? '').toString();
          } else if (errJson is Map && errJson['message'] != null) {
            detail = errJson['message'].toString();
          }
        } catch (_) {}

        if (response.statusCode == 401 || response.statusCode == 403) {
          throw AiGenerationException(
            'API Key 认证失败（HTTP ${response.statusCode}），请检查密钥是否正确。${detail.isEmpty ? '' : '\n$detail'}',
          );
        }
        if (response.statusCode == 429) {
          throw AiGenerationException(
            '接口请求频率受限或额度不足（HTTP 429）。${detail.isEmpty ? '' : '\n$detail'}',
          );
        }
        throw AiGenerationException(
          'AI 接口请求失败（HTTP ${response.statusCode}）${detail.isEmpty ? '' : '：$detail'}',
        );
      }

      final dynamic respJson = jsonDecode(bodyText);
      final choices = (respJson is Map) ? respJson['choices'] : null;
      if (choices is! List || choices.isEmpty) {
        throw const AiGenerationException('AI 接口返回结构异常：未找到 choices 内容');
      }

      final firstChoice = choices.first;
      final content = (firstChoice is Map && firstChoice['message'] is Map)
          ? (firstChoice['message']['content'] ?? '').toString()
          : '';
      if (content.trim().isEmpty) {
        throw const AiGenerationException('AI 返回内容为空，请重试或更换模型');
      }

      final cleanJson = extractCleanJsonPayload(content);
      final parsed = ImportService.parseJson(
        cleanJson,
        defaultDeckId: deckId,
      );

      if (parsed.questions.isEmpty) {
        // Fallback: if model returned Markdown-formatted questions instead of JSON
        final fallbackMd = ImportService.parseTxtOrMarkdown(
          content,
          defaultDeckId: deckId,
        );
        if (fallbackMd.questions.isNotEmpty) {
          return _applyDefaultChapter(fallbackMd.questions, defaultChapter);
        }
        throw const AiGenerationException('未能从 AI 响应中解析出有效题目，请重试');
      }

      return _applyDefaultChapter(parsed.questions, defaultChapter);
    } on TimeoutException {
      throw const AiGenerationException('AI 出题请求超时，请检查网络连接或适当精简讲义篇幅');
    } on AiGenerationException {
      rethrow;
    } catch (e) {
      throw AiGenerationException('AI 出题请求异常：$e');
    } finally {
      if (shouldCloseClient) {
        client.close();
      }
    }
  }

  static List<Question> _applyDefaultChapter(
    List<Question> questions,
    String? defaultChapter,
  ) {
    if (defaultChapter == null || defaultChapter.trim().isEmpty) {
      return questions;
    }
    return [
      for (var i = 0; i < questions.length; i++)
        questions[i].copyWith(
          orderIndex: i,
          chapter: questions[i].chapter == '默认章节'
              ? defaultChapter.trim()
              : questions[i].chapter,
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // 2. Key-Free Offline Rule-Based Smart Extraction (`generateQuestionsOffline`)
  // ---------------------------------------------------------------------------

  static List<Question> generateQuestionsOffline({
    required String sourceText,
    int count = 10,
    QuestionPreference preference = QuestionPreference.subjectiveFocus,
    String deckId = 'offline_generated',
    String? defaultChapter,
  }) {
    final cleaned = sourceText
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (cleaned.isEmpty) return const [];

    final targetCount = count.clamp(1, 50);
    final fallbackChapter =
        (defaultChapter != null && defaultChapter.trim().isNotEmpty)
            ? defaultChapter.trim()
            : '讲义核心考点';

    final blocks = _extractKnowledgeBlocks(
      cleaned,
      defaultChapter: fallbackChapter,
    );

    if (blocks.isEmpty) {
      return _fallbackSentenceCards(
        cleaned,
        count: targetCount,
        deckId: deckId,
        chapter: fallbackChapter,
      );
    }

    final subjectiveCards = <Question>[];
    for (final block in blocks) {
      subjectiveCards.add(
        _blockToSubjectiveQuestion(
          block,
          index: subjectiveCards.length,
          deckId: deckId,
        ),
      );
    }

    if (preference == QuestionPreference.subjectiveFocus) {
      return _selectBalancedQuestions(subjectiveCards, targetCount, deckId);
    }

    final objectiveCards = _buildOfflineObjectiveQuestions(
      blocks,
      deckId: deckId,
      desiredCount: preference == QuestionPreference.objectiveFocus
          ? targetCount
          : (targetCount + 1) ~/ 2,
    );

    if (preference == QuestionPreference.objectiveFocus) {
      final combined = [
        ...objectiveCards,
        if (objectiveCards.length < targetCount) ...subjectiveCards,
      ];
      return _selectBalancedQuestions(combined, targetCount, deckId);
    }

    // Mixed preference: interleave subjective memorization cards & objective quiz cards
    final interleaved = <Question>[];
    final maxLen = subjectiveCards.length > objectiveCards.length
        ? subjectiveCards.length
        : objectiveCards.length;
    for (var i = 0; i < maxLen; i++) {
      if (i < subjectiveCards.length) interleaved.add(subjectiveCards[i]);
      if (i < objectiveCards.length) interleaved.add(objectiveCards[i]);
    }
    return _selectBalancedQuestions(interleaved, targetCount, deckId);
  }

  static List<_KnowledgeBlock> _extractKnowledgeBlocks(
    String text, {
    required String defaultChapter,
  }) {
    final lines = text.split('\n');
    var currentChapter = defaultChapter;
    String? currentSectionHeading;
    final sectionBodyLines = <String>[];
    final blocks = <_KnowledgeBlock>[];

    final chapterRe = RegExp(
      r'^(?:#\s+|##\s*\*{0,2}第\s*[0-9一二三四五六七八九十]+\s*章|\*{0,2}第\s*[0-9一二三四五六七八九十]+\s*章)(.*)$',
    );
    final subHeadingRe = RegExp(
      r'^(?:##{1,3}\s+(.+)|(?:\d+\.\d+(?:\.\d+)?|[一二三四五六七八九十]+、|（[一二三四五六七八九十]+）)\s*(.{2,42}))$',
    );
    final termLineRe = RegExp(
      r'^(?:[\-\*•]|\d+[\.\、\)])?\s*\*{0,2}([^：:\n。！？]{2,22})\*{0,2}\s*(?:[：:]|\s+是指|\s+定义为)\s*(.{12,})$',
    );
    final topicIntroRe = RegExp(
      r'^([^：:\n]{4,36}?)(?:主要包括|包括以下|体现在|原因如下|特点如下|原则如下|措施如下|步骤如下|要点如下)[：:]?$',
    );

    const genericPointTitles = {
      '诱因多',
      '发展快',
      '影响广',
      '优点',
      '缺点',
      '注意',
      '注意事项',
      '核心定义',
      '工程意义',
      '总结',
      '小结',
      '备注',
      '解析',
      '参考答案',
      '答案',
      '原因',
      '措施',
      '特点',
      '意义',
      '作用',
    };

    void flushSection() {
      final nonEmpty = sectionBodyLines
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (nonEmpty.isEmpty) {
        sectionBodyLines.clear();
        return;
      }

      final heading = currentSectionHeading;
      final isDefinitionSection = heading != null &&
          RegExp(r'(?:概念|定义|名词|术语)').hasMatch(heading);

      // Check if section is primarily a list of standalone `Term: Definition` entries
      final termMatches = nonEmpty
          .map((l) => termLineRe.firstMatch(l))
          .whereType<RegExpMatch>()
          .toList();

      if (isDefinitionSection && termMatches.isNotEmpty) {
        for (final m in termMatches) {
          final term = _cleanMarkup(m.group(1)!);
          final def = _cleanMarkup(m.group(2)!);
          blocks.add(
            _KnowledgeBlock(
              chapter: currentChapter,
              heading: term,
              termName: term,
              termDefinition: def,
              points: _splitDefinitionIntoPoints(def),
              rawSummary: def,
            ),
          );
        }
        sectionBodyLines.clear();
        return;
      }

      // If we have a meaningful section heading + >= 2 lines/points, build a structured block!
      if (heading != null && nonEmpty.length >= 2) {
        final joined = nonEmpty.join('\n');
        var points = ImportService.extractAnswerPoints(joined);
        if (points.isEmpty) {
          points = _derivePointsFromLines(nonEmpty);
        }
        blocks.add(
          _KnowledgeBlock(
            chapter: currentChapter,
            heading: heading,
            points: points,
            rawSummary: joined,
          ),
        );
        sectionBodyLines.clear();
        return;
      }

      // Single-line or unheaded lines: extract `Term: Definition` cards or paragraph blocks
      final leftover = <String>[];
      for (final line in nonEmpty) {
        final tm = termLineRe.firstMatch(line);
        if (tm != null) {
          final term = _cleanMarkup(tm.group(1)!);
          final def = _cleanMarkup(tm.group(2)!);
          if (!genericPointTitles.contains(term) && term.length >= 2) {
            blocks.add(
              _KnowledgeBlock(
                chapter: currentChapter,
                heading: term,
                termName: term,
                termDefinition: def,
                points: _splitDefinitionIntoPoints(def),
                rawSummary: def,
              ),
            );
            continue;
          }
        }
        leftover.add(line);
      }

      if (leftover.isNotEmpty) {
        final combined = leftover.join('\n');
        final topicTitle =
            heading ?? _deriveTopicFromParagraph(leftover.first);
        final pts = _derivePointsFromLines(leftover);
        if (topicTitle.isNotEmpty && (pts.isNotEmpty || combined.length >= 18)) {
          blocks.add(
            _KnowledgeBlock(
              chapter: currentChapter,
              heading: topicTitle,
              points: pts,
              rawSummary: combined,
            ),
          );
        }
      }

      sectionBodyLines.clear();
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        if (currentSectionHeading == null && sectionBodyLines.length >= 2) {
          flushSection();
        }
        continue;
      }

      // Top-level chapter header
      if (line.startsWith('# ') ||
          RegExp(
            r'^(?:#{1,2}\s*)?\*{0,2}第\s*[0-9一二三四五六七八九十]+\s*章',
          ).hasMatch(line)) {
        if (chapterRe.hasMatch(line)) {
          flushSection();
          currentChapter = _cleanMarkup(line.replaceFirst(RegExp(r'^#{1,3}\s*'), ''));
          currentSectionHeading = null;
          continue;
        }
      }

      // Subheading (`## 1.2 xxx`, `### xxx`, `一、xxx`, `1.2 xxx`)
      final subMatch = subHeadingRe.firstMatch(line);
      if (subMatch != null) {
        flushSection();
        final rawSub = subMatch.group(1) ?? subMatch.group(2) ?? line;
        currentSectionHeading = _cleanMarkup(
          rawSub.replaceFirst(RegExp(r'^\d+\.\d+(?:\.\d+)?\s*'), ''),
        );
        continue;
      }

      // Topic intro line (`制药过程事故的特点主要包括：`)
      final introMatch = topicIntroRe.firstMatch(line);
      if (introMatch != null) {
        flushSection();
        currentSectionHeading = _cleanMarkup(introMatch.group(1)!);
        continue;
      }

      sectionBodyLines.add(line);
    }

    flushSection();
    return blocks;
  }

  static List<AnswerPoint> _splitDefinitionIntoPoints(String definition) {
    final clauses = definition
        .split(RegExp(r'[；;。]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (clauses.length >= 2) {
      return [
        AnswerPoint(title: '核心定义', detail: '${clauses.first}。'),
        AnswerPoint(
          title: '延伸要点',
          detail: '${clauses.sublist(1).join('；')}。',
        ),
      ];
    }
    return [AnswerPoint(title: '核心定义', detail: definition)];
  }

  static List<AnswerPoint> _derivePointsFromLines(List<String> lines) {
    final direct = ImportService.extractAnswerPoints(lines.join('\n'));
    if (direct.isNotEmpty) return direct;

    // Split sentences if single dense paragraph
    final units = lines.length >= 2
        ? lines
        : lines.first
            .split(RegExp(r'[。；]'))
            .map((s) => s.trim())
            .where((s) => s.length >= 8)
            .toList();

    if (units.length < 2) {
      if (units.length == 1) {
        return [AnswerPoint(title: '核心要点', detail: _cleanBulletPrefix(units.first))];
      }
      return const [];
    }

    final pts = <AnswerPoint>[];
    for (var i = 0; i < units.length && i < 6; i++) {
      final clean = _cleanBulletPrefix(_cleanMarkup(units[i]));
      if (clean.isEmpty) continue;
      final commaIdx = clean.indexOf(RegExp(r'[，,：:]'));
      if (commaIdx >= 2 && commaIdx <= 12 && commaIdx + 4 < clean.length) {
        pts.add(
          AnswerPoint(
            title: clean.substring(0, commaIdx).trim(),
            detail: clean.substring(commaIdx + 1).trim(),
          ),
        );
      } else {
        pts.add(AnswerPoint(title: '要点 ${pts.length + 1}', detail: clean));
      }
    }
    return pts;
  }

  static Question _blockToSubjectiveQuestion(
    _KnowledgeBlock block, {
    required int index,
    required String deckId,
  }) {
    if (block.isTerm) {
      final points = block.points;
      final answerText = points
          .map((p) => '${p.title}\n${p.detail}')
          .join('\n\n');
      return Question(
        id: '${deckId}_q_$index',
        deckId: deckId,
        chapter: block.chapter,
        orderIndex: index,
        type: QuestionType.termDefinition,
        stem: block.termName!,
        answerPoints: points,
        answerText: answerText,
      );
    }

    final heading = block.heading.trim();
    final bool isWhyOrHow =
        heading.contains('原因') ||
        heading.contains('为什么') ||
        heading.contains('机理') ||
        heading.contains('特点') ||
        heading.contains('意义');
    final type = isWhyOrHow ? QuestionType.thinking : QuestionType.shortAnswer;
    final stem = _formatHeadingAsQuestionStem(heading);
    final points = block.points;
    final answerText = points.isNotEmpty
        ? points.map((p) => '${p.title}\n${p.detail}').join('\n\n')
        : block.rawSummary;

    return Question(
      id: '${deckId}_q_$index',
      deckId: deckId,
      chapter: block.chapter,
      orderIndex: index,
      type: type,
      stem: stem,
      answerPoints: points,
      answerText: answerText,
    );
  }

  static String _formatHeadingAsQuestionStem(String heading) {
    final h = heading.trim();
    if (h.endsWith('？') || h.endsWith('?')) return h;
    if (RegExp(r'^(?:简述|试述|分析|说明|列举|为什么|如何)').hasMatch(h)) {
      return '$h？';
    }
    if (h.contains('特点') || h.contains('特征')) {
      return '$h主要体现在哪些方面？';
    }
    if (h.contains('原则') || h.contains('策略') || h.contains('要素')) {
      return '简述$h包含哪些核心内容？';
    }
    if (h.contains('原因') || h.contains('机理')) {
      return '试分析$h有哪些？';
    }
    if (h.contains('措施') || h.contains('方法') || h.contains('步骤')) {
      return '简述$h的关键实施要点。';
    }
    return '简述「$h」的核心内容与要点。';
  }

  static List<Question> _buildOfflineObjectiveQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final termBlocks = blocks.where((b) => b.isTerm).toList();
    final multiPointBlocks = blocks.where((b) => b.points.length >= 3).toList();

    // 1. Multiple-choice cards from multi-point knowledge blocks
    for (final b in multiPointBlocks) {
      if (result.length >= desiredCount) break;
      final selectedPts = b.points.take(4).toList();
      if (selectedPts.length < 3) continue;

      const labels = ['A', 'B', 'C', 'D'];
      final options = <QuestionOption>[];
      final correct = <String>[];
      for (var i = 0; i < selectedPts.length && i < 4; i++) {
        final p = selectedPts[i];
        final text = p.title.startsWith('要点')
            ? p.detail
            : '${p.title}：${p.detail}';
        options.add(QuestionOption(label: labels[i], text: text));
        correct.add(labels[i]);
      }
      if (options.length == 3) {
        options.add(
          const QuestionOption(
            label: 'D',
            text: '无需开展任何风险评估与过程控制措施',
          ),
        );
      }

      result.add(
        Question(
          id: '${deckId}_obj_${result.length}',
          deckId: deckId,
          chapter: b.chapter,
          orderIndex: result.length,
          type: QuestionType.multipleChoice,
          stem: '关于「${b.heading}」，下列哪些表述属于其核心要点？',
          options: options,
          correctOptionLabels: correct,
          answerText: '正确答案：${correct.join('、')}',
          explanation: selectedPts
              .map((p) => '${p.title}：${p.detail}')
              .join('；'),
        ),
      );
    }

    // 2. Single-choice & True/False cards from extracted Term definitions
    for (var i = 0; i < termBlocks.length; i++) {
      if (result.length >= desiredCount) break;
      final tb = termBlocks[i];

      if (termBlocks.length >= 2) {
        final distractors = <String>[
          for (var j = 0; j < termBlocks.length; j++)
            if (j != i) termBlocks[j].termDefinition!,
        ];
        while (distractors.length < 3) {
          distractors.add('与${tb.termName}无关的常规公用工程辅助参数指标');
        }

        const labels = ['A', 'B', 'C', 'D'];
        final correctSlot = i % 4;
        final options = <QuestionOption>[];
        var dIdx = 0;
        for (var slot = 0; slot < 4; slot++) {
          if (slot == correctSlot) {
            options.add(
              QuestionOption(label: labels[slot], text: tb.termDefinition!),
            );
          } else {
            options.add(
              QuestionOption(label: labels[slot], text: distractors[dIdx++]),
            );
          }
        }
        final correctLabel = labels[correctSlot];
        result.add(
          Question(
            id: '${deckId}_obj_${result.length}',
            deckId: deckId,
            chapter: tb.chapter,
            orderIndex: result.length,
            type: QuestionType.singleChoice,
            stem: '下列关于「${tb.termName}」的定义描述，哪一项是正确的？',
            options: options,
            correctOptionLabels: [correctLabel],
            answerText: '正确答案：$correctLabel',
            explanation: '${tb.termName}：${tb.termDefinition}',
          ),
        );
      }

      if (result.length < desiredCount) {
        final isTrue = i.isEven || termBlocks.length < 2;
        final other = termBlocks[(i + 1) % termBlocks.length];
        final shownDef = isTrue ? tb.termDefinition! : other.termDefinition!;
        result.add(
          Question(
            id: '${deckId}_obj_${result.length}',
            deckId: deckId,
            chapter: tb.chapter,
            orderIndex: result.length,
            type: QuestionType.trueFalse,
            stem: '判断：「${tb.termName}」是指$shownDef',
            options: const [
              QuestionOption(label: 'A', text: '正确'),
              QuestionOption(label: 'B', text: '错误'),
            ],
            correctOptionLabels: [isTrue ? 'A' : 'B'],
            answerText: isTrue ? '正确答案：A（正确）' : '正确答案：B（错误）',
            explanation: isTrue
                ? '表述正确。${tb.termName}：${tb.termDefinition}'
                : '张冠李戴：题干描述的是「${other.termName}」；而「${tb.termName}」应为：${tb.termDefinition}',
          ),
        );
      }
    }

    return result;
  }

  static List<Question> _fallbackSentenceCards(
    String text, {
    required int count,
    required String deckId,
    required String chapter,
  }) {
    final sentences = text
        .split(RegExp(r'[。！？\n]+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 10)
        .toList();
    if (sentences.isEmpty) {
      return [
        Question(
          id: '${deckId}_q_0',
          deckId: deckId,
          chapter: chapter,
          orderIndex: 0,
          type: QuestionType.thinking,
          stem: '简述本段复习资料的核心要点。',
          answerPoints: [AnswerPoint(title: '核心内容', detail: text)],
          answerText: '核心内容\n$text',
        ),
      ];
    }

    final out = <Question>[];
    final groupSize = sentences.length >= 4 ? 2 : 1;
    for (var i = 0;
        i < sentences.length && out.length < count;
        i += groupSize) {
      final slice = sentences.skip(i).take(groupSize).toList();
      final topic = _deriveTopicFromParagraph(slice.first);
      final pts = [
        for (var j = 0; j < slice.length; j++)
          AnswerPoint(title: '要点 ${j + 1}', detail: '${slice[j]}。'),
      ];
      out.add(
        Question(
          id: '${deckId}_q_${out.length}',
          deckId: deckId,
          chapter: chapter,
          orderIndex: out.length,
          type: QuestionType.shortAnswer,
          stem: '简述关于「$topic」的核心知识点。',
          answerPoints: pts,
          answerText: pts.map((p) => '${p.title}\n${p.detail}').join('\n\n'),
        ),
      );
    }
    return out;
  }

  static List<Question> _selectBalancedQuestions(
    List<Question> all,
    int targetCount,
    String deckId,
  ) {
    if (all.isEmpty) return const [];
    final selected = <Question>[];
    if (all.length <= targetCount) {
      selected.addAll(all);
    } else {
      for (var i = 0; i < targetCount; i++) {
        final idx = (i * all.length) ~/ targetCount;
        selected.add(all[idx]);
      }
    }
    return [
      for (var i = 0; i < selected.length; i++)
        selected[i].copyWith(
          id: '${deckId}_q_$i',
          deckId: deckId,
          orderIndex: i,
        ),
    ];
  }

  static String _cleanMarkup(String s) {
    return s
        .replaceAll('**', '')
        .replaceAll('__', '')
        .replaceAll('`', '')
        .trim();
  }

  static String _cleanBulletPrefix(String s) {
    return s
        .replaceFirst(
          RegExp(r'^(?:[\-\*•]|\d+[\.\、\)]|[①②③④⑤⑥⑦⑧⑨⑩]|\([0-9一二三四五六]+\))\s*'),
          '',
        )
        .trim();
  }

  static String _deriveTopicFromParagraph(String line) {
    final clean = _cleanBulletPrefix(_cleanMarkup(line));
    final stopIdx = clean.indexOf(RegExp(r'[，,。：:；;]'));
    if (stopIdx >= 3 && stopIdx <= 20) {
      return clean.substring(0, stopIdx).trim();
    }
    return clean.length <= 18 ? clean : '${clean.substring(0, 18)}…';
  }
}
