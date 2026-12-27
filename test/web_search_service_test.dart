import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:qingti_app/models/app_settings.dart';
import 'package:qingti_app/models/question.dart';
import 'package:qingti_app/screens/web_hub_screen.dart';
import 'package:qingti_app/services/web_search_service.dart';
import 'package:qingti_app/state/app_state.dart';
import 'package:qingti_app/widgets/question_search_sheet.dart';

http.Response _utf8JsonResponse(Object body, {int statusCode = 200}) {
  final bytes = utf8.encode(jsonEncode(body));
  return http.Response.bytes(
    Uint8List.fromList(bytes),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

http.Response _utf8TextResponse(
  String text, {
  int statusCode = 200,
  String contentType = 'text/plain; charset=utf-8',
}) {
  final bytes = utf8.encode(text);
  return http.Response.bytes(
    Uint8List.fromList(bytes),
    statusCode,
    headers: {'content-type': contentType},
  );
}

void main() {
  group('1. 题干核心检索词提取 (extractSearchKeywords)', () {
    test('自动剥离设问虚词与标点，保留核心专业术语', () {
      final kw1 = WebSearchService.extractSearchKeywords(
        '制药过程事故可体现出哪些特点？',
      );
      expect(kw1, contains('制药过程事故'));
      expect(kw1, contains('特点'));
      expect(kw1, isNot(contains('可体现出哪些')));
      expect(kw1, isNot(contains('？')));

      final kw2 = WebSearchService.extractSearchKeywords(
        '1. 【单选题】制药工业生产中，下列哪项是间歇式反应工艺最突出的安全风险来源？',
      );
      expect(kw2, contains('间歇式反应工艺'));
      expect(kw2, isNot(contains('下列哪项')));
      expect(kw2, isNot(contains('最突出的')));

      final kw3 = WebSearchService.extractSearchKeywords(
        '简述制药企业溶剂使用过程中的主要危险类型及防控要点。',
      );
      expect(kw3, isNot(contains('简述')));
      expect(kw3, contains('制药企业溶剂使用'));
    });

    test('保留括号内的关键专业英文缩写并剥离填空下划线', () {
      final kwAcronym = WebSearchService.extractSearchKeywords(
        '危险与可操作性分析（HAZOP）是以________为引导，对工艺参数偏离设计意图所导致的危险和可操作性问题进行系统识别的方法。',
      );
      expect(kwAcronym, contains('危险与可操作性分析'));
      expect(kwAcronym, contains('HAZOP'));
      expect(kwAcronym, isNot(contains('____')));

      final kwMtsr = WebSearchService.extractSearchKeywords('最大合成反应温度（MTSR）');
      expect(kwMtsr, contains('最大合成反应温度'));
      expect(kwMtsr, contains('MTSR'));
    });
  });

  group('2. Wikipedia & OpenAlex 多源联网检索与 JSON 解析', () {
    test('reconstructOpenAlexAbstract 准确还原英文与中文倒排索引摘要', () {
      final enAbstract = WebSearchService.reconstructOpenAlexAbstract({
        'Thermal': [0],
        'runaway': [1],
        'in': [2],
        'batch': [3],
        'reactors': [4],
        'is': [5],
        'critical.': [6],
      });
      expect(enAbstract, 'Thermal runaway in batch reactors is critical.');

      final zhAbstract = WebSearchService.reconstructOpenAlexAbstract({
        '制药过程': [0],
        '热风险评估': [1],
        '至关重要。': [2],
      });
      expect(zhAbstract, '制药过程热风险评估至关重要。');
    });

    test('searchPublicKnowledge 并发解析中文维基、OpenAlex 与英文维基补充源并去重', () async {
      final mockClient = MockClient((request) async {
        final host = request.url.host;
        final params = request.url.queryParameters;

        if (host == 'zh.wikipedia.org') {
          expect(params['origin'], '*');
          if (params['list'] == 'search') {
            return _utf8JsonResponse({
              'query': {
                'search': [
                  {
                    'pageid': 1001,
                    'title': '热失控',
                    'snippet':
                        '<span class="searchmatch">热失控</span>是指放热反应升温加速进一步放热的现象。',
                  },
                ],
              },
            });
          }
          if (params['prop'] == 'extracts') {
            return _utf8JsonResponse({
              'query': {
                'pages': {
                  '1001': {
                    'pageid': 1001,
                    'title': '热失控',
                    'extract':
                        '热失控（Thermal runaway）是指温度升高引发放热速率指数上升，进而导致反应体系温度与压力失控骤升的过程。',
                  },
                },
              },
            });
          }
        }

        if (host == 'api.openalex.org') {
          return _utf8JsonResponse({
            'results': [
              {
                'id': 'https://openalex.org/W123456',
                'display_name':
                    'Thermal Runaway Risk Assessment in Batch Pharmaceutical Reactors',
                'publication_year': 2024,
                'doi': 'https://doi.org/10.1016/j.psep.2024.01.001',
                'primary_location': {
                  'source': {'display_name': 'Process Safety and Environmental Protection'},
                },
                'authorships': [
                  {
                    'author': {'display_name': 'Francis Stoessel'},
                  },
                ],
                'abstract_inverted_index': {
                  'Calorimetric': [0],
                  'evaluation': [1],
                  'of': [2],
                  'MTSR': [3],
                  'and': [4],
                  'TMRad': [5],
                  'prevents': [6],
                  'runaway.': [7],
                },
              },
            ],
          });
        }

        if (host == 'en.wikipedia.org') {
          if (params['list'] == 'search') {
            return _utf8JsonResponse({
              'query': {
                'search': [
                  {
                    'pageid': 2002,
                    'title': 'Thermal runaway',
                    'snippet': 'Thermal runaway occurs in chemical engineering.',
                  },
                ],
              },
            });
          }
          if (params['prop'] == 'extracts') {
            return _utf8JsonResponse({
              'query': {
                'pages': {
                  '2002': {
                    'pageid': 2002,
                    'title': 'Thermal runaway',
                    'extract':
                        'Thermal runaway describes a process that is accelerated by increased temperature, releasing energy that further increases temperature.',
                  },
                },
              },
            });
          }
        }

        return _utf8TextResponse('Not Found', statusCode: 404);
      });

      final service = WebSearchService(client: mockClient);
      final items = await service.searchPublicKnowledge('热失控 MTSR');

      expect(items.length, 3);
      expect(items[0].sourceName, '维基百科 (中文)');
      expect(items[0].title, '热失控');
      expect(items[0].fullContent, contains('放热速率指数上升'));

      expect(items[1].sourceName, 'OpenAlex 学术 (2024)');
      expect(items[1].url, 'https://doi.org/10.1016/j.psep.2024.01.001');
      expect(
        items[1].fullContent,
        contains('Calorimetric evaluation of MTSR and TMRad prevents runaway.'),
      );

      // 中文维基少于 3 条，自动补充英文维基条目
      expect(items[2].sourceName, 'Wikipedia (EN)');
      expect(items[2].title, 'Thermal runaway');
    });

    test('单源接口报错（如 HTTP 500）不影响其余知识源正常返回', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'zh.wikipedia.org') {
          return _utf8TextResponse('Server Error', statusCode: 500);
        }
        if (request.url.host == 'api.openalex.org') {
          return _utf8JsonResponse({
            'results': [
              {
                'id': 'https://openalex.org/W999',
                'display_name': 'Inherently Safer Design in Chemical Plants',
                'publication_year': 2023,
                'doi': '10.1002/prs.12345',
                'abstract_inverted_index': {
                  'Minimize,': [0],
                  'substitute,': [1],
                  'moderate,': [2],
                  'simplify.': [3],
                },
              },
            ],
          });
        }
        return _utf8JsonResponse({'query': {'search': []}});
      });

      final service = WebSearchService(client: mockClient);
      final items = await service.searchPublicKnowledge('本质安全设计');

      expect(items.length, 1);
      expect(items.first.title, 'Inherently Safer Design in Chemical Plants');
      expect(items.first.url, 'https://doi.org/10.1002/prs.12345');
    });
  });

  group('3. 网页 URL 双引擎抓取与 HTML 净化正文提取', () {
    test('normalizeWebUrl 自动补全 https:// 并校验非法格式', () {
      expect(
        WebSearchService.normalizeWebUrl('zh.wikipedia.org/wiki/青霉素'),
        startsWith('https://zh.wikipedia.org/wiki/'),
      );
      expect(
        () => WebSearchService.normalizeWebUrl('   '),
        throwsFormatException,
      );
      expect(
        () => WebSearchService.normalizeWebUrl('not_a_valid_host'),
        throwsFormatException,
      );
    });

    test('extractReadableTextFromHtml 剔除脚本样式导航噪音并保留 h1~h3 与列表结构', () {
      const sampleHtml = '''
<!DOCTYPE html>
<html>
<head>
  <title>青霉素药理笔记 - 医学复习网</title>
  <style>.ad { display:block; }</style>
  <script>console.log("tracking");</script>
</head>
<body>
  <header>顶部网站登录导航栏</header>
  <nav><a href="/home">首页</a><a href="/ads">推广课程</a></nav>
  <article>
    <h1>青霉素药理学核心考点</h1>
    <p>青霉素（Penicillin）是指分子中含有青霉烷、能破坏细菌细胞壁并在细菌繁殖期起杀菌作用的一类β-内酰胺类抗生素。</p>
    <h2>主要临床不良反应</h2>
    <ul>
      <li>过敏反应：最常见且最严重，严重者可发生过敏性休克，用药前必须进行皮试。</li>
      <li>赫氏反应：治疗梅毒或钩端螺旋体病时因病原体大量裂解释放毒素引起发热寒战。</li>
    </ul>
  </article>
  <aside>侧边栏广告推荐</aside>
  <footer>版权所有 2026 底部备案信息</footer>
</body>
</html>
''';

      final parsed = WebSearchService.extractArticleFromHtml(
        sampleHtml,
        sourceUrl: 'https://med.example.com/penicillin',
      );

      expect(parsed.title, '青霉素药理笔记');
      expect(parsed.content, contains('# 青霉素药理学核心考点'));
      expect(parsed.content, contains('## 主要临床不良反应'));
      expect(parsed.content, contains('- 过敏反应：最常见且最严重'));
      expect(parsed.content, isNot(contains('tracking')));
      expect(parsed.content, isNot(contains('顶部网站登录导航栏')));
      expect(parsed.content, isNot(contains('侧边栏广告推荐')));
      expect(parsed.content, isNot(contains('版权所有 2026')));
    });

    test('fetchWebPageArticle 优先使用 Jina Reader，受限时无缝回退 HTML 提取器', () async {
      // 场景 A：Jina Reader 第一引擎正常返回
      final jinaClient = MockClient((request) async {
        expect(request.url.host, 'r.jina.ai');
        return _utf8TextResponse(
          'Title: 化工传热基础\n'
          'URL Source: https://chem.example.com/heat\n\n'
          'Markdown Content:\n'
          '# 传热的三种基本方式\n\n'
          '- 热传导：依靠微观粒子热运动传递热量。\n'
          '- 热对流：流体宏观相对位移引起的热量传递。\n'
          '- 热辐射：以电磁波形式发射和吸收能量。',
        );
      });

      final articleA = await WebSearchService(client: jinaClient)
          .fetchWebPageArticle('chem.example.com/heat');
      expect(articleA.title, '化工传热基础');
      expect(articleA.engine, contains('Jina'));
      expect(articleA.content, contains('# 传热的三种基本方式'));

      // 场景 B：Jina 超时/503，自动回退直接抓取 HTML 正文
      final fallbackClient = MockClient((request) async {
        if (request.url.host == 'r.jina.ai') {
          return _utf8TextResponse('Service Unavailable', statusCode: 503);
        }
        return _utf8TextResponse(
          '<html><head><title>HAZOP分析指南</title></head>'
          '<body><nav>导航菜单</nav><main>'
          '<h2>HAZOP核心要素</h2>'
          '<p>HAZOP分析是指以引导词为核心，系统识别工艺参数偏差的原因与后果的安全评价方法。</p>'
          '</main><footer>页脚</footer></body></html>',
          contentType: 'text/html; charset=utf-8',
        );
      });

      final articleB = await WebSearchService(client: fallbackClient)
          .fetchWebPageArticle('https://safety.example.com/hazop');
      expect(articleB.title, 'HAZOP分析指南');
      expect(articleB.engine, contains('HTML'));
      expect(articleB.content, contains('## HAZOP核心要素'));
      expect(articleB.content, isNot(contains('导航菜单')));
    });
  });

  group('4. 免 Key 网页资料转结构化 Question 题卡与延伸讲解', () {
    test('convertMaterialsToQuestions (useAi: false) 智能切分标题、定义与要点列表并附带 sourceUrl', () async {
      const studyMaterial = '''
# 最大合成反应温度
最大合成反应温度（MTSR）是指在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度。MTSR 是判断失控合成反应是否触发二次分解的关键温度阈值。

## 本质安全设计四大原则
- 最小化：显著减少危险化学品在反应器内的在线持液量。
- 替代：采用低毒高闪点溶剂替换高危易燃溶剂。
- 缓和：在更温和的温度与压力条件下开展反应。
- 简化：消除冗余复杂管线以减少人为误操作概率。

## 制药溶剂安全防控措施
1. 防火防爆：低闪点有机溶剂车间应采用氮气惰化保护与静电跨接接地。
2. 职业健康防护：采用密闭投料与局部排风，减少有机蒸气职业暴露。
''';

      final service = WebSearchService();
      final cards = await service.convertMaterialsToQuestions(
        topicTitle: '反应安全与本质安全',
        combinedContent: studyMaterial,
        sourceUrl: 'https://zh.wikipedia.org/wiki/本质安全',
        settings: const AppSettings(),
        useAi: false,
        targetCount: 6,
      );

      expect(cards.length, greaterThanOrEqualTo(3));
      for (final card in cards) {
        expect(card.stem.trim(), isNotEmpty);
        expect(card.chapter, '反应安全与本质安全');
        expect(card.sourceUrl, 'https://zh.wikipedia.org/wiki/本质安全');
        expect(card.displayAnswerSummary, isNot('暂无参考答案'));
        if (!card.type.isObjective) {
          expect(card.effectiveAnswerPoints, isNotEmpty);
        }
      }

      // 验证首张定义型段落被识别为名词解释且包含核心定义分点
      final termCard = cards.firstWhere(
        (c) => c.type == QuestionType.termDefinition,
      );
      expect(termCard.stem, contains('最大合成反应温度'));
      expect(termCard.effectiveAnswerPoints.first.detail, contains('冷却失效'));

      // 验证列表型章节被切分为 4 个结构化 AnswerPoint
      final isdCard = cards.firstWhere(
        (c) => c.stem.contains('本质安全设计四大原则'),
      );
      expect(isdCard.effectiveAnswerPoints.length, 4);
      expect(isdCard.effectiveAnswerPoints.first.title, '最小化');
    });

    test('generateAiQuestionInsight 在未配 API Key 时生成包含剖析与首字口诀的结构化速览', () async {
      const sampleQ = Question(
        id: 'q_test_18',
        deckId: 'deck_1',
        type: QuestionType.thinking,
        stem: '制药过程事故可体现出哪些特点？',
        answerPoints: [
          AnswerPoint(title: '诱因多', detail: '多品种间歇生产易引起误投料。'),
          AnswerPoint(title: '发展快', detail: '反应失控导致温压骤升。'),
          AnswerPoint(title: '影响广', detail: '毒物扩散危及人员和周边环境。'),
        ],
      );

      final service = WebSearchService();
      final insight = await service.generateAiQuestionInsight(
        sampleQ,
        const [
          WebKnowledgeItem(
            title: '化工过程安全',
            snippet: '过程安全重点防控失控反应、泄漏与爆炸事故。',
            fullContent: '过程安全重点防控失控反应、泄漏与爆炸事故。',
            sourceName: '维基百科 (中文)',
            url: 'https://zh.wikipedia.org/wiki/化工安全',
          ),
        ],
        const AppSettings(aiApiKey: ''),
      );

      expect(insight, contains('【深度考点剖析】'));
      expect(insight, contains('【助记口诀与速记骨架】'));
      expect(insight, contains('诱因多 → 发展快 → 影响广'));
      expect(insight, contains('诱发影'));
      expect(insight, contains('化工过程安全'));
    });
  });

  group('5. QuestionSearchPanel 嵌入式分栏交互测试', () {
    testWidgets('iPad 右侧常驻分栏在题目切换 (didUpdateWidget) 时自动刷新检索词', (tester) async {
      final appState = AppStateController()..initializeInMemory();
      const q1 = Question(
        id: 'q_1',
        deckId: 'sample_pharma_safety_v1',
        stem: '制药过程事故可体现出哪些特点？',
      );
      const q2 = Question(
        id: 'q_2',
        deckId: 'sample_pharma_safety_v1',
        stem: '简述最大合成反应温度（MTSR）的工程意义。',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuestionSearchPanel(
              question: q1,
              appState: appState,
              isEmbeddedPane: true,
            ),
          ),
        ),
      );

      expect(find.text('百度搜索'), findsOneWidget);
      expect(find.text('Bing'), findsOneWidget);
      expect(find.text('百度百科'), findsOneWidget);
      expect(find.text('知乎'), findsOneWidget);
      expect(find.text('百度学术'), findsOneWidget);

      final textField1 = tester.widget<TextField>(find.byType(TextField));
      expect(textField1.controller?.text, contains('制药过程事故'));

      // 切换到下一题 q2，验证 didUpdateWidget 自动更新检索词
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuestionSearchPanel(
              question: q2,
              appState: appState,
              isEmbeddedPane: true,
            ),
          ),
        ),
      );
      await tester.pump();

      final textField2 = tester.widget<TextField>(find.byType(TextField));
      expect(textField2.controller?.text, contains('最大合成反应温度'));
      expect(textField2.controller?.text, contains('MTSR'));
    });
  });

  group('6. WebHubScreen 双模式自适应与免 Key 转题卡测试', () {
    testWidgets('支持双模式切换、正文编辑转题卡预览与自适应布局无溢出', (tester) async {
      tester.view.physicalSize = const Size(1180, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final appState = AppStateController()..initializeInMemory();

      await tester.pumpWidget(
        MaterialApp(
          home: WebHubScreen(appState: appState),
        ),
      );

      // 默认模式一：展示热门示例快捷标签
      expect(find.text('制药过程安全'), findsOneWidget);
      expect(find.text('热失控反应'), findsOneWidget);

      // 切换至模式二：网页链接(URL)抓取
      await tester.tap(find.text('网页链接(URL)抓取'));
      await tester.pumpAndSettle();

      expect(find.text('抓取网页正文'), findsOneWidget);

      // 在标题与正文框填入资料，测试免 Key 本地规则一键转题卡
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(1), '化工原理传热专题');
      await tester.enterText(
        textFields.at(2),
        '# 传热基本方式\n'
        '- 热传导：物体各部分无相对位移时依靠微观粒子热运动传热。\n'
        '- 热对流：依靠流体质点宏观运动实现热量传递。\n'
        '- 热辐射：通过电磁波传递热能，无需介质。',
      );
      await tester.pump();

      await tester.tap(find.text('免 Key 本地规则一键转题卡'));
      await tester.pumpAndSettle();

      expect(find.text('保存为新题库'), findsOneWidget);
      expect(find.text('并入现有题库'), findsOneWidget);
      expect(find.text('热传导'), findsOneWidget);
    });

    testWidgets('iPhone 窄屏与 iPad 宽屏下渲染多题型 FilterChip 无溢出，切换题型并免 Key 生成预览正常', (tester) async {
      final appState = AppStateController()..initializeInMemory();

      // 1) iPhone 390x844 尺寸验证多题型芯片与切换、生成预览无溢出
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: WebHubScreen(appState: appState),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('生成题型（可多选）：'), findsOneWidget);
      for (final label in const ['单选题', '判断题', '填空题', '解答题', '思考题']) {
        expect(find.widgetWithText(FilterChip, label), findsOneWidget);
      }

      // 切到 URL 抓取模式并输入测试资料
      await tester.tap(find.text('网页链接(URL)抓取'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '热失控与本质安全');
      await tester.enterText(
        fields.at(2),
        '# 最大合成反应温度\n'
        '最大合成反应温度（MTSR）是指在目标合成反应冷却失效时，未反应物料继续绝热放热所能达到的最高体系温度。\n\n'
        '## 本质安全设计原则\n'
        '- 最小化：减少危险化学品在反应器内的在线持液量。\n'
        '- 替代：采用低毒高闪点溶剂替换高危易燃溶剂。\n'
        '- 缓和：在更温和的温度与压力条件下开展反应。',
      );
      await tester.pump();

      // 取消勾选「单选题」与「思考题」，仅保留「判断题」「填空题」「解答题」
      final mobileList = find.byType(ListView).first;
      final mobileScrollable = find
          .descendant(
            of: mobileList,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('免 Key 本地规则一键转题卡'),
        220,
        scrollable: mobileScrollable,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, '单选题'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilterChip, '思考题'));
      await tester.pump();

      await tester.tap(find.text('免 Key 本地规则一键转题卡'));
      await tester.pumpAndSettle();

      // 滚动查看预览区，验证三类新题型预览胶囊与标识正常渲染且无溢出
      await tester.scrollUntilVisible(
        find.text('保存为新题库'),
        220,
        scrollable: mobileScrollable,
      );
      await tester.pumpAndSettle();

      // 向下继续滚动加载后续预览卡片
      await tester.scrollUntilVisible(
        find.text('填空标准答案').first,
        220,
        scrollable: mobileScrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('填空标准答案'), findsWidgets);
      expect(find.textContaining('第 1 空：'), findsWidgets);

      await tester.scrollUntilVisible(
        find.text('参考解答（分步）').first,
        220,
        scrollable: mobileScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('参考解答（分步）'), findsWidgets);

      // 回滚验证判断题标识
      await tester.scrollUntilVisible(
        find.text('✓ 正确').first,
        -220,
        scrollable: mobileScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('✓ 正确'), findsWidgets);
      expect(find.text('✕ 错误'), findsWidgets);
      expect(tester.takeException(), isNull);

      // 2) iPad 1180x820 宽屏双栏工作台下同样无溢出且所有题型芯片可见
      tester.view.physicalSize = const Size(1180, 820);
      await tester.pumpAndSettle();

      expect(find.text('生成题型（可多选）：'), findsOneWidget);
      for (final label in const ['单选题', '判断题', '填空题', '解答题', '思考题']) {
        expect(find.widgetWithText(FilterChip, label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('7. 多题型转换规格验证（填空题 / 判断题 / 解答题）', () {
    test('convertMaterialsToQuestions (useAi: false) 按 targetTypes 精准均衡生成填空、判断、解答题并带 sourceUrl', () async {
      const material = '''
# 最大合成反应温度
最大合成反应温度（MTSR）是指在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度。MTSR 是判断失控合成反应是否触发二次分解的关键温度阈值。

## 本质安全设计四大原则
- 最小化：显著减少危险化学品在反应器内的在线持液量。
- 替代：采用低毒高闪点溶剂替换高危易燃溶剂。
- 缓和：在更温和的温度与压力条件下开展反应。
- 简化：消除冗余复杂管线以减少人为误操作概率。

## 制药溶剂安全防控措施
1. 防火防爆：低闪点有机溶剂车间必须采用氮气惰化保护与静电跨接接地。
2. 职业健康防护：采用密闭投料与局部排风，减少有机蒸气职业暴露。
''';

      const sourceUrl = 'https://zh.wikipedia.org/wiki/本质安全';
      const targetTypes = {
        QuestionType.fillBlank,
        QuestionType.trueFalse,
        QuestionType.essay,
      };

      final service = WebSearchService();
      final cards = await service.convertMaterialsToQuestions(
        topicTitle: '反应安全与本质安全',
        combinedContent: material,
        sourceUrl: sourceUrl,
        settings: const AppSettings(),
        useAi: false,
        targetCount: 6,
        targetTypes: targetTypes,
      );

      expect(cards.length, 6);
      for (final card in cards) {
        expect(targetTypes.contains(card.type), isTrue);
        expect(card.sourceUrl, sourceUrl);
        expect(card.stem.trim(), isNotEmpty);
      }

      final fillBlanks =
          cards.where((c) => c.type == QuestionType.fillBlank).toList();
      final trueFalses =
          cards.where((c) => c.type == QuestionType.trueFalse).toList();
      final essays = cards.where((c) => c.type == QuestionType.essay).toList();

      expect(fillBlanks.length, 2);
      expect(trueFalses.length, 2);
      expect(essays.length, 2);

      for (final q in fillBlanks) {
        expect(q.stem, contains('________'));
        expect(q.effectiveBlankAnswers, isNotEmpty);
      }

      for (final q in trueFalses) {
        expect(q.trueFalseCorrectValue, isNotNull);
        expect(q.effectiveOptions.length, 2);
        expect(q.correctOptionLabels, isNotEmpty);
      }

      for (final q in essays) {
        expect(q.effectiveAnswerPoints.length, greaterThanOrEqualTo(2));
        expect(q.effectiveAnswerPoints.first.title, contains('步骤 1'));
      }
    });

    test('convertMaterialsToQuestions (useAi: true) 传递 targetTypes 约束并正确解析 blankAnswers / blanks / essay', () async {
      String capturedRequestBody = '';
      final mockClient = MockClient((request) async {
        capturedRequestBody = utf8.decode(request.bodyBytes);
        return _utf8JsonResponse({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'type': 'fillBlank',
                    'stem': 'HAZOP 分析以 ________ 为引导词，系统识别 ________ 的偏差。',
                    'blanks': ['引导词|Guide Words', '工艺参数'],
                    'explanation': 'HAZOP 核心定义',
                  },
                  {
                    'type': 'trueFalse',
                    'stem': '判断：MTSR 高于 TD24 时意味着合成失控可能触发二次分解反应。',
                    'options': [
                      {'label': 'A', 'text': '正确'},
                      {'label': 'B', 'text': '错误'},
                    ],
                    'correctOptionLabels': ['A'],
                    'explanation': '符合 Stoessel 临界度评估判据。',
                  },
                  {
                    'type': 'essay',
                    'stem': '结合 Stoessel 评估框架，分步阐述间歇反应热风险评估流程。',
                    'answerPoints': [
                      {'title': '步骤 1：测定工艺温度参数', 'detail': '获取 Tp、MTSR、MTT 与 TD24。'},
                      {'title': '步骤 2：划分临界度等级', 'detail': '比较四者高低顺序并制定工程控制措施。'},
                    ],
                    'explanation': '热风险五级分类法',
                  },
                  {
                    'type': 'singleChoice',
                    'stem': '此题不在目标题型内，应被严格过滤。',
                    'options': [
                      {'label': 'A', 'text': '1'},
                      {'label': 'B', 'text': '2'},
                    ],
                    'correctOptionLabels': ['A'],
                  },
                ]),
              },
            },
          ],
        });
      });

      final service = WebSearchService(client: mockClient);
      const targetTypes = {
        QuestionType.fillBlank,
        QuestionType.trueFalse,
        QuestionType.essay,
      };

      final cards = await service.convertMaterialsToQuestions(
        topicTitle: '过程热风险',
        combinedContent: 'HAZOP 与 Stoessel 反应热风险评估正文资料。',
        sourceUrl: 'https://example.com/stoessel',
        settings: const AppSettings(aiApiKey: 'sk-test-key'),
        useAi: true,
        targetCount: 3,
        targetTypes: targetTypes,
      );

      expect(capturedRequestBody, contains('fillBlank'));
      expect(capturedRequestBody, contains('trueFalse'));
      expect(capturedRequestBody, contains('essay'));
      expect(cards.length, 3);
      expect(cards.every((c) => targetTypes.contains(c.type)), isTrue);
      expect(cards.every((c) => c.sourceUrl == 'https://example.com/stoessel'), isTrue);

      final fb = cards.firstWhere((c) => c.type == QuestionType.fillBlank);
      expect(fb.effectiveBlankAnswers, ['引导词|Guide Words', '工艺参数']);

      final tf = cards.firstWhere((c) => c.type == QuestionType.trueFalse);
      expect(tf.trueFalseCorrectValue, isTrue);

      final essay = cards.firstWhere((c) => c.type == QuestionType.essay);
      expect(essay.effectiveAnswerPoints.length, 2);
      expect(essay.effectiveAnswerPoints.first.title, '步骤 1：测定工艺温度参数');
    });
  });
}
