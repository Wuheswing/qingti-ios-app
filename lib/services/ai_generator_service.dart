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
    promptInstruction:
        '以解答题（essay）、思考题（thinking）、简答题（shortAnswer）和名词解释（termDefinition）为主，每道题必须拆解为 2~4 个结构化记忆要点或分步解答步骤（answerPoints: title + detail），适合高效背诵与综合答题。',
  ),
  objectiveFocus(
    label: '客观选择刷题卡',
    shortLabel: '选择判断填空为主',
    promptInstruction:
        '以单选题（singleChoice）、多选题（multipleChoice）、判断题（trueFalse）和填空题（fillBlank）为主，单选/多选提供 A/B/C/D 四个有区分度的选项，判断题提供 A=正确、B=错误，填空题用 ________ 标出 1~3 个空位并提供 blankAnswers，并附简明解析（explanation）。',
  ),
  mixed(
    label: '综合混合题型',
    shortLabel: '综合题型',
    promptInstruction:
        '均衡组合单选题（singleChoice）、多选题（multipleChoice）、判断题（trueFalse）、填空题（fillBlank，含 ________ 空位与 blankAnswers）、解答题（essay，含分步 answerPoints）与思考题（thinking），兼顾刷题自测、精准填空与分步作答。',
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

  static Set<QuestionType> defaultTypesForPreference(
    QuestionPreference preference,
  ) {
    switch (preference) {
      case QuestionPreference.subjectiveFocus:
        return {
          QuestionType.essay,
          QuestionType.shortAnswer,
          QuestionType.thinking,
          QuestionType.termDefinition,
        };
      case QuestionPreference.objectiveFocus:
        return {
          QuestionType.singleChoice,
          QuestionType.multipleChoice,
          QuestionType.trueFalse,
          QuestionType.fillBlank,
        };
      case QuestionPreference.mixed:
        return {
          QuestionType.singleChoice,
          QuestionType.multipleChoice,
          QuestionType.trueFalse,
          QuestionType.fillBlank,
          QuestionType.essay,
          QuestionType.thinking,
        };
    }
  }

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
    Set<QuestionType>? selectedTypes,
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

    final effectiveSelectedTypes =
        (selectedTypes != null && selectedTypes.isNotEmpty)
        ? QuestionType.values.where(selectedTypes.contains).toList()
        : const <QuestionType>[];

    final systemPrompt = '''你是一位专业的高校课程与职业资格考试命题专家。请根据用户提供的复习讲义或课堂笔记，精准提炼核心考点并生成高质量中文复习题库。
你必须且只能输出合法的 JSON 数组（不要输出任何额外说明文字或 Markdown 解释），数组中每个题目对象的结构如下：
[
  {
    "chapter": "所属章节名称（可从讲义标题提取，无章节则填核心主题）",
    "type": "singleChoice | multipleChoice | trueFalse | fillBlank | essay | shortAnswer | thinking | termDefinition",
    "stem": "清晰准确的题干内容（填空题必须用 ________ 标出 1~3 个空位）",
    "options": [
      {"label": "A", "text": "选项内容"},
      {"label": "B", "text": "选项内容"}
    ],
    "correctOptionLabels": ["A"],
    "blankAnswers": ["空1答案", "空2答案"],
    "answerPoints": [
      {"title": "要点或步骤标题（如：步骤 1：... / 结论：...）", "detail": "该要点或步骤的完整专业阐述"}
    ],
    "answerText": "参考答案汇总文本",
    "explanation": "考点解析、判别依据或助记口诀"
  }
]
8 种题型命题规范：
1. 填空题(fillBlank)：必须在 stem 中使用 ________ 精准挖出 1~3 个核心关键词空位；options、correctOptionLabels、answerPoints 传空数组 []；必须提供与空位一一对应的 blankAnswers 字符串数组（如 ["引导词", "工艺参数"]，同义词可用 | 分隔如 "导热系数|热导率"），并在 answerText 汇总填空答案，附简明 explanation。
2. 判断题(trueFalse)：options 固定为 [{"label":"A","text":"正确"},{"label":"B","text":"错误"}]，correctOptionLabels 填 ["A"] 或 ["B"]，blankAnswers 与 answerPoints 传空数组 []，并在 explanation 说明判别依据（错误命题需指出正确结论）。
3. 解答题(essay)：用于综合分析、推导、计算或案例应用；options、correctOptionLabels、blankAnswers 传空数组 []；必须拆解为 2~4 个条理清晰的分步 answerPoints，标题规范为「步骤 1：...」「步骤 2：...」「结论：...」，详细写出推理分析与作答要点。
4. 单选题(singleChoice) / 多选题(multipleChoice)：提供 A/B/C/D 四个有区分度的选项，correctOptionLabels 填正确字母数组（如 ["B"] 或 ["A","C","D"]），blankAnswers 传空数组 []，附简明解析。
5. 思考题(thinking) / 简答题(shortAnswer) / 名词解释(termDefinition)：options、correctOptionLabels、blankAnswers 传空数组 []，提供 2~4 个条理分明的 answerPoints（每个含精炼 title 小标题和完整 detail 阐述，便于分点卡片背诵）。''';

    final String typeConstraintInstruction;
    if (effectiveSelectedTypes.isNotEmpty) {
      final typeListText = effectiveSelectedTypes
          .map((t) => '${t.label}(${t.name})')
          .join('、');
      final extraReminders = <String>[];
      if (effectiveSelectedTypes.contains(QuestionType.fillBlank)) {
        extraReminders.add('填空题(fillBlank)务必在 stem 中使用 ________ 标出 1~3 个空位，并填写 blankAnswers 数组');
      }
      if (effectiveSelectedTypes.contains(QuestionType.trueFalse)) {
        extraReminders.add('判断题(trueFalse)务必固定 options 为 A=正确/B=错误并填写 correctOptionLabels');
      }
      if (effectiveSelectedTypes.contains(QuestionType.essay)) {
        extraReminders.add('解答题(essay)务必在 answerPoints 中按「步骤 1 / 步骤 2 / 结论」分步拆解作答过程');
      }
      typeConstraintInstruction =
          '【严格题型限定】必须且只能在以下已勾选的 ${effectiveSelectedTypes.length} 种题型范围内均衡命题，严禁生成任何未勾选的题型：$typeListText。'
          '${extraReminders.isEmpty ? '' : '\n补充规范：${extraReminders.join('；')}。'}';
    } else {
      typeConstraintInstruction = '题型偏好要求：${preference.promptInstruction}';
    }

    final userPrompt = '''请基于以下复习资料生成 $safeCount 道高质量题目。
$typeConstraintInstruction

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
    Set<QuestionType>? selectedTypes,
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

    var blocks = _extractKnowledgeBlocks(
      cleaned,
      defaultChapter: fallbackChapter,
    );

    // If user explicitly selected specific question types, strictly generate ONLY those types!
    if (selectedTypes != null && selectedTypes.isNotEmpty) {
      if (blocks.isEmpty) {
        blocks = _synthesizeFallbackBlocks(
          cleaned,
          chapter: fallbackChapter,
        );
      }
      final orderedTypes = QuestionType.values
          .where(selectedTypes.contains)
          .toList();
      final perTypeDesired =
          ((targetCount + orderedTypes.length - 1) ~/ orderedTypes.length) + 2;

      final pools = <QuestionType, List<Question>>{};
      for (final qType in orderedTypes) {
        pools[qType] = _buildOfflinePoolForType(
          qType,
          blocks,
          deckId: deckId,
          desiredCount: perTypeDesired,
        );
      }

      final balanced = <Question>[];
      final seenStems = <String>{};
      final cursors = <QuestionType, int>{
        for (final t in orderedTypes) t: 0,
      };

      var progressed = true;
      while (balanced.length < targetCount && progressed) {
        progressed = false;
        for (final t in orderedTypes) {
          if (balanced.length >= targetCount) break;
          final pool = pools[t] ?? const <Question>[];
          var idx = cursors[t] ?? 0;
          while (idx < pool.length) {
            final candidate = pool[idx++];
            final stemKey = '${candidate.type.name}::${candidate.stem.trim()}';
            if (seenStems.add(stemKey)) {
              balanced.add(candidate);
              progressed = true;
              break;
            }
          }
          cursors[t] = idx;
        }
      }

      return [
        for (var i = 0; i < balanced.length; i++)
          balanced[i].copyWith(
            id: '${deckId}_q_$i',
            deckId: deckId,
            orderIndex: i,
          ),
      ];
    }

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

  static List<Question> _buildOfflinePoolForType(
    QuestionType type,
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    switch (type) {
      case QuestionType.fillBlank:
        return _buildOfflineFillBlankQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.trueFalse:
        return _buildOfflineTrueFalseQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.essay:
        return _buildOfflineEssayQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.singleChoice:
        return _buildOfflineSingleChoiceQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.multipleChoice:
        return _buildOfflineMultipleChoiceQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.shortAnswer:
        return _buildOfflineSubjectiveByType(
          blocks,
          targetType: QuestionType.shortAnswer,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.thinking:
        return _buildOfflineSubjectiveByType(
          blocks,
          targetType: QuestionType.thinking,
          deckId: deckId,
          desiredCount: desiredCount,
        );
      case QuestionType.termDefinition:
        return _buildOfflineTermDefinitionQuestions(
          blocks,
          deckId: deckId,
          desiredCount: desiredCount,
        );
    }
  }

  static List<_KnowledgeBlock> _synthesizeFallbackBlocks(
    String text, {
    required String chapter,
  }) {
    final sentences = text
        .split(RegExp(r'[。！？\n]+'))
        .map((s) => _cleanBulletPrefix(_cleanMarkup(s)))
        .where((s) => s.length >= 8)
        .toList();
    if (sentences.isEmpty) {
      return [
        _KnowledgeBlock(
          chapter: chapter,
          heading: _deriveTopicFromParagraph(text),
          points: [AnswerPoint(title: '核心内容', detail: text)],
          rawSummary: text,
        ),
      ];
    }

    final blocks = <_KnowledgeBlock>[];
    final groupSize = sentences.length >= 4 ? 2 : 1;
    for (var i = 0; i < sentences.length; i += groupSize) {
      final slice = sentences.skip(i).take(groupSize).toList();
      final topic = _deriveTopicFromParagraph(slice.first);
      final pts = [
        for (var j = 0; j < slice.length; j++)
          AnswerPoint(title: '要点 ${j + 1}', detail: '${slice[j]}。'),
      ];
      blocks.add(
        _KnowledgeBlock(
          chapter: chapter,
          heading: topic.isEmpty ? '核心考点 ${blocks.length + 1}' : topic,
          points: pts,
          rawSummary: slice.join('。'),
        ),
      );
    }
    return blocks;
  }

  static List<Question> _buildOfflineFillBlankQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final termBlocks = blocks.where((b) => b.isTerm).toList();
    final regularBlocks = blocks.where((b) => !b.isTerm).toList();

    Question makeFillQuestion({
      required String chapter,
      required String stem,
      required List<String> blankAnswers,
      required String explanation,
    }) {
      final cleanBlanks = blankAnswers
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final summary = cleanBlanks.length >= 2
          ? [
              for (var i = 0; i < cleanBlanks.length; i++)
                '第 ${i + 1} 空：${cleanBlanks[i]}',
            ].join('\n')
          : (cleanBlanks.isNotEmpty ? cleanBlanks.first : '');
      return Question(
        id: '${deckId}_fb_${result.length}',
        deckId: deckId,
        chapter: chapter,
        orderIndex: result.length,
        type: QuestionType.fillBlank,
        stem: stem,
        blankAnswers: cleanBlanks,
        answerText: summary,
        explanation: explanation,
      );
    }

    // 1. Multi-blank & single-blank from Term definition blocks
    for (final tb in termBlocks) {
      if (result.length >= desiredCount) break;
      final term = tb.termName!.trim();
      final def = tb.termDefinition!.trim();
      final kw = _extractBlankKeywordFromSentence(def, exclude: term);
      if (kw != null && def.contains(kw)) {
        final maskedDef = def.replaceFirst(kw, '________');
        result.add(
          makeFillQuestion(
            chapter: tb.chapter,
            stem: '「________」的定义是指：$maskedDef',
            blankAnswers: [term, kw],
            explanation: '$term：$def',
          ),
        );
      } else {
        result.add(
          makeFillQuestion(
            chapter: tb.chapter,
            stem: '$def 这一核心概念称为 ________。',
            blankAnswers: [term],
            explanation: '$term：$def',
          ),
        );
      }
    }

    // 2. Multi-blank summary cards from multi-point knowledge blocks
    for (final b in regularBlocks) {
      if (result.length >= desiredCount) break;
      final namedPoints = b.points
          .where((p) => !p.title.startsWith('要点') && p.title.trim().length >= 2)
          .toList();
      if (namedPoints.length >= 2) {
        final chosen = namedPoints.take(3).toList();
        final blanksStr = List.filled(chosen.length, '________').join('、');
        final suffix = namedPoints.length > chosen.length ? '等核心要点。' : '。';
        result.add(
          makeFillQuestion(
            chapter: b.chapter,
            stem: '关于「${b.heading}」，其核心要点包括：$blanksStr$suffix',
            blankAnswers: chosen.map((p) => p.title.trim()).toList(),
            explanation: b.points
                .map((p) => '${p.title}：${p.detail}')
                .join('；'),
          ),
        );
      }
    }

    // 3. Point-level cloze extraction from regular blocks (for additional fillBlank depth)
    for (final b in regularBlocks) {
      for (final p in b.points) {
        if (result.length >= desiredCount) break;
        final detail = p.detail.trim();
        if (detail.length < 10) continue;
        final hasNamedTitle =
            !p.title.startsWith('要点') && p.title.trim().length >= 2;
        final kw = _extractBlankKeywordFromSentence(
          detail,
          exclude: hasNamedTitle ? p.title : b.heading,
        );
        if (hasNamedTitle && kw != null && detail.contains(kw)) {
          final masked = detail.replaceFirst(kw, '________');
          result.add(
            makeFillQuestion(
              chapter: b.chapter,
              stem: '在「${b.heading}」中，________的关键内容表现为：$masked',
              blankAnswers: [p.title.trim(), kw],
              explanation: '${p.title}：$detail',
            ),
          );
        } else if (kw != null && detail.contains(kw)) {
          final masked = detail.replaceFirst(kw, '________');
          result.add(
            makeFillQuestion(
              chapter: b.chapter,
              stem: '在「${b.heading}」中，$masked',
              blankAnswers: [kw],
              explanation: '${b.heading} — $detail',
            ),
          );
        } else if (hasNamedTitle) {
          result.add(
            makeFillQuestion(
              chapter: b.chapter,
              stem: '在「${b.heading}」中，表现为「$detail」的核心要点是 ________。',
              blankAnswers: [p.title.trim()],
              explanation: '${p.title}：$detail',
            ),
          );
        }
      }
      if (result.length >= desiredCount) break;
    }

    return result;
  }

  /// Extracts a high-value technical term, acronym, numeric metric, or core noun phrase
  /// from a Chinese/English knowledge sentence for cloze blanking.
  static String? _extractBlankKeywordFromSentence(
    String sentence, {
    String? exclude,
  }) {
    final excluded = (exclude ?? '').trim();

    bool isValidCandidate(String c) {
      final t = c.trim();
      if (t.length < 2 || t.length > 16) return false;
      if (excluded.isNotEmpty &&
          (t == excluded || excluded.contains(t) || t.contains(excluded))) {
        return false;
      }
      const stopWords = {
        '是指',
        '可以',
        '能够',
        '容易',
        '导致',
        '主要',
        '核心',
        '通过',
        '进行',
        '以及',
        '或者',
        '由于',
        '为了',
        '其中',
        '一般',
        '通常',
        '具有',
        '属于',
        '包括',
        '需要',
        '应当',
        '应该',
      };
      return !stopWords.contains(t);
    }

    // Priority 1: Technical term with English acronym in parentheses e.g. `微通道连续流反应器`, `安全仪表系统（SIS）`
    final acronymParen = RegExp(
      r'([\u4e00-\u9fff]{2,10}[（\(][A-Za-z][A-Za-z0-9\-]{1,10}[）\)])',
    ).firstMatch(sentence);
    if (acronymParen != null && isValidCandidate(acronymParen.group(1)!)) {
      return acronymParen.group(1)!.trim();
    }

    // Priority 2: Standalone English acronym / technical token (e.g. `MTSR`, `TMRad`, `HAZOP`, `SIL`)
    final acronym = RegExp(
      r'\b([A-Z][A-Za-z0-9\-]{1,9})\b',
    ).firstMatch(sentence);
    if (acronym != null && isValidCandidate(acronym.group(1)!)) {
      return acronym.group(1)!.trim();
    }

    // Priority 3: Numeric threshold + unit (e.g. `8 小时`, `24 小时`, `十六项`, `100℃`)
    final metric = RegExp(
      r'(\d+(?:\.\d+)?\s*(?:小时|分钟|秒|天|℃|K|MPa|kPa|%|倍|级|项)|[一二三四五六七八九十百千万两]{1,3}(?:项|大|种|个|级|类))',
    ).firstMatch(sentence);
    if (metric != null && isValidCandidate(metric.group(1)!)) {
      return metric.group(1)!.trim();
    }

    // Priority 4: Quoted term `「...」` / `“...”`
    final quoted = RegExp(r'[「“"《]([^」”"》]{2,14})[」”"》]').firstMatch(sentence);
    if (quoted != null && isValidCandidate(quoted.group(1)!)) {
      return quoted.group(1)!.trim();
    }

    // Priority 5: Technical noun suffix match (反应器、温度、压力、风险、原理、工艺、效率、机制、参数、能力、分解、污染、泄漏、爆炸、时间、文件...)
    final techNoun = RegExp(
      r'([\u4e00-\u9fff]{1,6}(?:反应器|反应釜|换热面积|比表面积|放热反应|二次分解|热失控|持液量|温度|压力|阈值|基准|溶剂|粉尘|工艺|参数|文件|联锁|误操作|污染|泄漏|爆炸|效率|能力|速率|时间|系统|原则|措施|指标|方法))',
    ).firstMatch(sentence);
    if (techNoun != null && isValidCandidate(techNoun.group(1)!)) {
      return techNoun.group(1)!.trim();
    }

    // Priority 6: Clean middle clause fragment (3~8 CJK chars)
    final cjkMatch = RegExp(r'[\u4e00-\u9fff]{3,8}').allMatches(sentence);
    for (final m in cjkMatch) {
      final cand = m.group(0)!;
      if (isValidCandidate(cand)) return cand;
    }

    return null;
  }

  static List<Question> _buildOfflineTrueFalseQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final termBlocks = blocks.where((b) => b.isTerm).toList();
    final regularBlocks = blocks.where((b) => !b.isTerm).toList();

    Question makeTfQuestion({
      required String chapter,
      required String stem,
      required bool isTrue,
      required String explanation,
    }) {
      return Question(
        id: '${deckId}_tf_${result.length}',
        deckId: deckId,
        chapter: chapter,
        orderIndex: result.length,
        type: QuestionType.trueFalse,
        stem: stem,
        options: const [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ],
        correctOptionLabels: [isTrue ? 'A' : 'B'],
        answerText: isTrue ? '正确答案：A（正确）' : '正确答案：B（错误）',
        explanation: explanation,
      );
    }

    // 1. From Term blocks (alternating True / False)
    for (var i = 0; i < termBlocks.length && result.length < desiredCount; i++) {
      final tb = termBlocks[i];
      final isTrue = i.isEven || termBlocks.length < 2;
      final other = termBlocks[(i + 1) % termBlocks.length];
      final shownDef = isTrue ? tb.termDefinition! : other.termDefinition!;
      result.add(
        makeTfQuestion(
          chapter: tb.chapter,
          stem: '判断：「${tb.termName}」是指$shownDef',
          isTrue: isTrue,
          explanation: isTrue
              ? '表述正确。${tb.termName}：${tb.termDefinition}'
              : '张冠李戴：题干描述的是「${other.termName}」；而「${tb.termName}」应为：${tb.termDefinition}',
        ),
      );
    }

    // 2. From Regular knowledge blocks (both True and False statements!)
    var toggleIndex = result.length;
    for (final b in regularBlocks) {
      for (final p in b.points) {
        if (result.length >= desiredCount) break;
        final detail = p.detail.trim();
        if (detail.length < 8) continue;
        final hasNamedTitle =
            !p.title.startsWith('要点') && p.title.trim().length >= 2;
        final wantTrue = toggleIndex.isEven;
        toggleIndex++;

        if (wantTrue) {
          final statement = hasNamedTitle
              ? '在「${b.heading}」中，「${p.title}」表现为：$detail'
              : '关于「${b.heading}」：$detail';
          result.add(
            makeTfQuestion(
              chapter: b.chapter,
              stem: '判断：$statement',
              isTrue: true,
              explanation: '表述正确，与讲义「${b.heading}」核心要点一致。',
            ),
          );
        } else {
          final negated = _tryBuildNegatedStatement(detail);
          if (negated != null) {
            final statement = hasNamedTitle
                ? '在「${b.heading}」中，「${p.title}」表现为：${negated.mutated}'
                : '关于「${b.heading}」：${negated.mutated}';
            result.add(
              makeTfQuestion(
                chapter: b.chapter,
                stem: '判断：$statement',
                isTrue: false,
                explanation:
                    '表述错误（原表述将「${negated.originalToken}」误改为「${negated.replacedToken}」）。正确内容应为：$detail',
              ),
            );
          } else if (hasNamedTitle) {
            result.add(
              makeTfQuestion(
                chapter: b.chapter,
                stem: '判断：「${p.title}」与「${b.heading}」无关，在工艺分析与复习中可完全忽略。',
                isTrue: false,
                explanation: '表述错误。「${p.title}」正是「${b.heading}」的重要组成部分：$detail',
              ),
            );
          } else {
            result.add(
              makeTfQuestion(
                chapter: b.chapter,
                stem: '判断：在「${b.heading}」的评估与控制中，无需关注「${_deriveTopicFromParagraph(detail)}」相关影响。',
                isTrue: false,
                explanation: '表述错误。正确要点为：$detail',
              ),
            );
          }
        }
      }
      if (result.length >= desiredCount) break;
    }

    return result;
  }

  static ({String mutated, String originalToken, String replacedToken})?
  _tryBuildNegatedStatement(String detail) {
    const antonymPairs = [
      ('显著下降', '显著上升'),
      ('显著上升', '显著下降'),
      ('大幅减少', '大幅增加'),
      ('大幅增加', '大幅减少'),
      ('大幅降低', '大幅提高'),
      ('大幅提高', '大幅降低'),
      ('显著降低', '显著提高'),
      ('显著提高', '显著降低'),
      ('延长', '大幅缩短'),
      ('缩短', '大幅延长'),
      ('降低', '显著提高'),
      ('减少', '成倍增加'),
      ('消除', '主动增加'),
      ('增加', '完全取消'),
      ('更容易', '不可能'),
      ('容易', '绝不会'),
      ('必须', '无需'),
      ('严禁', '允许随意'),
      ('低毒', '剧毒'),
      ('高闪点', '极低闪点'),
      ('温和', '极端高温高压'),
    ];
    for (final (orig, repl) in antonymPairs) {
      if (detail.contains(orig)) {
        return (
          mutated: detail.replaceFirst(orig, repl),
          originalToken: orig,
          replacedToken: repl,
        );
      }
    }
    return null;
  }

  static List<Question> _buildOfflineEssayQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    // Prefer rich multi-point blocks first, then remaining blocks
    final orderedBlocks = [
      ...blocks.where((b) => !b.isTerm && b.points.length >= 2),
      ...blocks.where((b) => !b.isTerm && b.points.length < 2),
      ...blocks.where((b) => b.isTerm),
    ];

    for (final b in orderedBlocks) {
      if (result.length >= desiredCount) break;
      final heading = b.isTerm ? b.termName! : b.heading;

      final String stem;
      if (b.isTerm) {
        stem = '请结合专业原理，分步骤系统解答「$heading」的核心定义、判定机制及工程应用意义。';
      } else if (heading.contains('原因') ||
          heading.contains('机理') ||
          heading.contains('风险')) {
        stem = '结合工程实际，请分步骤系统分析「$heading」，并总结综合防控结论。';
      } else if (heading.contains('策略') ||
          heading.contains('原则') ||
          heading.contains('措施') ||
          heading.contains('方法') ||
          heading.contains('步骤')) {
        stem = '请分步骤详细阐述「$heading」的具体实施要点，并给出综合应用结论。';
      } else {
        stem = '请结合讲义核心内容，分步骤全面解答「$heading」的关键维度与综合结论。';
      }

      final steps = <AnswerPoint>[];
      final sourcePoints = b.points.isNotEmpty
          ? b.points.take(4).toList()
          : [AnswerPoint(title: '核心原理', detail: b.rawSummary)];

      for (var i = 0; i < sourcePoints.length; i++) {
        final p = sourcePoints[i];
        final cleanTitle = p.title.startsWith('要点') ? '核心分析' : p.title;
        steps.add(
          AnswerPoint(
            title: '步骤 ${i + 1}：$cleanTitle',
            detail: p.detail,
          ),
        );
      }

      final keyTitles = sourcePoints
          .map((p) => p.title.startsWith('要点') ? _deriveTopicFromParagraph(p.detail) : p.title)
          .where((t) => t.isNotEmpty)
          .take(4)
          .toList();
      steps.add(
        AnswerPoint(
          title: '结论：综合归纳',
          detail: keyTitles.isNotEmpty
              ? '综上，围绕「$heading」需系统落实${keyTitles.join('、')}等关键环节，做到原理清晰、措施到位。'
              : '综上，应全面掌握「$heading」的核心机理与工程控制要点。',
        ),
      );

      final answerText =
          steps.map((p) => '${p.title}\n${p.detail}').join('\n\n');

      result.add(
        Question(
          id: '${deckId}_essay_${result.length}',
          deckId: deckId,
          chapter: b.chapter,
          orderIndex: result.length,
          type: QuestionType.essay,
          stem: stem,
          answerPoints: steps,
          answerText: answerText,
          explanation: '解答题建议严格按「步骤 1 → 步骤 2 → 结论」分层作答，突出踩分关键词。',
        ),
      );
    }

    return result;
  }

  static List<Question> _buildOfflineSingleChoiceQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final termBlocks = blocks.where((b) => b.isTerm).toList();
    final regularBlocks = blocks.where((b) => !b.isTerm).toList();

    for (var i = 0; i < termBlocks.length && result.length < desiredCount; i++) {
      final tb = termBlocks[i];
      final distractors = <String>[
        for (var j = 0; j < termBlocks.length; j++)
          if (j != i) termBlocks[j].termDefinition!,
      ];
      while (distractors.length < 3) {
        distractors.add(
          '与${tb.termName}无关的常规辅助参数指标（干扰项 ${distractors.length + 1}）',
        );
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
          id: '${deckId}_sc_${result.length}',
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

    // Supplement from regular blocks if needed
    for (var i = 0; i < regularBlocks.length && result.length < desiredCount; i++) {
      final b = regularBlocks[i];
      if (b.points.isEmpty) continue;
      final rightPoint = b.points.first;
      final rightText = rightPoint.title.startsWith('要点')
          ? rightPoint.detail
          : '${rightPoint.title}：${rightPoint.detail}';
      const labels = ['A', 'B', 'C', 'D'];
      final correctSlot = i % 4;
      final distractors = [
        '与「${b.heading}」完全无关，无需开展过程分析',
        '仅适用于静态常温常压环境，在放大生产中可忽略',
        '仅依靠事后被动处置即可完全替代源头控制',
      ];
      final options = <QuestionOption>[];
      var dIdx = 0;
      for (var slot = 0; slot < 4; slot++) {
        options.add(
          QuestionOption(
            label: labels[slot],
            text: slot == correctSlot ? rightText : distractors[dIdx++],
          ),
        );
      }
      final correctLabel = labels[correctSlot];
      result.add(
        Question(
          id: '${deckId}_sc_${result.length}',
          deckId: deckId,
          chapter: b.chapter,
          orderIndex: result.length,
          type: QuestionType.singleChoice,
          stem: '关于「${b.heading}」，下列哪一项表述是正确的？',
          options: options,
          correctOptionLabels: [correctLabel],
          answerText: '正确答案：$correctLabel',
          explanation: rightText,
        ),
      );
    }

    return result;
  }

  static List<Question> _buildOfflineMultipleChoiceQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final multiPointBlocks = blocks.where((b) => b.points.length >= 2).toList();

    for (final b in multiPointBlocks) {
      if (result.length >= desiredCount) break;
      final selectedPts = b.points.take(4).toList();
      if (selectedPts.length < 2) continue;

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
      const fillerDistractors = [
        '无需开展任何风险评估与过程控制措施',
        '在所有工况下均可忽略安全裕度与参数监测',
      ];
      var fillerIdx = 0;
      while (options.length < 4 && fillerIdx < fillerDistractors.length) {
        options.add(
          QuestionOption(
            label: labels[options.length],
            text: fillerDistractors[fillerIdx++],
          ),
        );
      }

      result.add(
        Question(
          id: '${deckId}_mc_${result.length}',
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
    return result;
  }

  static List<Question> _buildOfflineSubjectiveByType(
    List<_KnowledgeBlock> blocks, {
    required QuestionType targetType,
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final ordered = [
      ...blocks.where((b) => !b.isTerm),
      ...blocks.where((b) => b.isTerm),
    ];
    for (final b in ordered) {
      if (result.length >= desiredCount) break;
      final base = _blockToSubjectiveQuestion(
        b,
        index: result.length,
        deckId: deckId,
      );
      final stem = b.isTerm
          ? (targetType == QuestionType.thinking
                ? '为什么需要重点掌握「${b.termName}」？请阐述其核心定义与工程意义。'
                : '简述「${b.termName}」的核心定义与主要作用。')
          : base.stem;
      result.add(
        base.copyWith(
          id: '${deckId}_${targetType.name}_${result.length}',
          orderIndex: result.length,
          type: targetType,
          stem: stem,
        ),
      );
    }
    return result;
  }

  static List<Question> _buildOfflineTermDefinitionQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final result = <Question>[];
    final ordered = [
      ...blocks.where((b) => b.isTerm),
      ...blocks.where((b) => !b.isTerm),
    ];
    for (final b in ordered) {
      if (result.length >= desiredCount) break;
      final termTitle = b.isTerm ? b.termName! : b.heading;
      final points = b.points.isNotEmpty
          ? b.points
          : [AnswerPoint(title: '核心定义', detail: b.rawSummary)];
      final answerText =
          points.map((p) => '${p.title}\n${p.detail}').join('\n\n');
      result.add(
        Question(
          id: '${deckId}_term_${result.length}',
          deckId: deckId,
          chapter: b.chapter,
          orderIndex: result.length,
          type: QuestionType.termDefinition,
          stem: termTitle,
          answerPoints: points,
          answerText: answerText,
        ),
      );
    }
    return result;
  }

  static List<Question> _buildOfflineObjectiveQuestions(
    List<_KnowledgeBlock> blocks, {
    required String deckId,
    required int desiredCount,
  }) {
    final multi = _buildOfflineMultipleChoiceQuestions(
      blocks,
      deckId: deckId,
      desiredCount: desiredCount,
    );
    final single = _buildOfflineSingleChoiceQuestions(
      blocks,
      deckId: deckId,
      desiredCount: desiredCount,
    );
    final tf = _buildOfflineTrueFalseQuestions(
      blocks,
      deckId: deckId,
      desiredCount: desiredCount,
    );
    final result = <Question>[];
    final maxLen = [multi.length, single.length, tf.length]
        .reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < maxLen && result.length < desiredCount; i++) {
      if (i < multi.length && result.length < desiredCount) {
        result.add(multi[i]);
      }
      if (i < single.length && result.length < desiredCount) {
        result.add(single[i]);
      }
      if (i < tf.length && result.length < desiredCount) {
        result.add(tf[i]);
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
