import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qingti_app/main.dart';
import 'package:qingti_app/models/app_settings.dart';
import 'package:qingti_app/models/question.dart';
import 'package:qingti_app/state/app_state.dart';

void main() {
  AppStateController createTestState({AppSettings? settings}) {
    final state = AppStateController();
    state.initializeInMemory(initialSettings: settings);
    return state;
  }

  testWidgets(
    'Opens built-in deck right on Question 18 in Memorize Mode matching reference UI',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState();
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      // Verify DecksScreen renders built-in sample deck
      expect(find.text('制药工程安全与过程控制'), findsOneWidget);
      expect(find.text('继续背题'), findsOneWidget);

      // Tap sample deck card to enter StudyScreen
      await tester.tap(find.text('制药工程安全与过程控制'));
      await tester.pumpAndSettle();

      // Verify top mode tabs & tools button
      expect(find.text('答题模式'), findsOneWidget);
      expect(find.text('背题模式'), findsOneWidget);
      expect(find.text('工具'), findsOneWidget);

      // Verify progress info: 18 / 20 and chapter
      expect(find.text('18'), findsOneWidget);
      expect(find.text(' / 20'), findsOneWidget);
      expect(find.text('第 1 章  绪论'), findsOneWidget);

      // Verify Question 18 badge, stem, and structured reference answer points
      expect(find.text('思考题'), findsOneWidget);
      expect(find.text('制药过程事故可体现出哪些特点？'), findsOneWidget);
      expect(find.text('参考答案'), findsOneWidget);
      expect(find.text('诱因多'), findsOneWidget);
      expect(find.text('发展快'), findsOneWidget);
      expect(find.text('影响广'), findsOneWidget);
      expect(
        find.text('多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。'),
        findsOneWidget,
      );

      // Verify bottom fixed 4-column action bar
      expect(find.text('上一题'), findsOneWidget);
      expect(find.text('收藏'), findsOneWidget);
      expect(find.text('答题卡'), findsOneWidget);
      expect(find.text('下一题'), findsOneWidget);
    },
  );

  testWidgets(
    'Mode switching, favorite toggling, prev/next navigation, and AnswerSheetModal jump work properly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState();
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.tap(find.text('继续背题'));
      await tester.pumpAndSettle();

      // 1. Toggle favorite on Question 18
      expect(find.text('收藏'), findsOneWidget);
      await tester.tap(find.text('收藏'));
      await tester.pumpAndSettle();
      expect(find.text('已收藏'), findsOneWidget);
      expect(appState.allFavoriteQuestions.length, 1);

      // Toggle favorite off
      await tester.tap(find.text('已收藏'));
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsOneWidget);
      expect(appState.allFavoriteQuestions.length, 0);

      // 2. Switch to Quiz Mode (答题模式) on subjective Question 18
      await tester.tap(find.text('答题模式'));
      await tester.pumpAndSettle();
      expect(find.text('查看参考答案'), findsOneWidget);

      await tester.tap(find.text('查看参考答案'));
      await tester.pumpAndSettle();
      expect(find.text('诱因多'), findsOneWidget);
      expect(find.text('没记住（记入错题）'), findsOneWidget);
      expect(find.text('有点模糊'), findsOneWidget);
      expect(find.text('已掌握'), findsOneWidget);

      // Rate as wrong -> recorded into wrong questions
      await tester.ensureVisible(find.text('没记住（记入错题）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('没记住（记入错题）'));
      await tester.pumpAndSettle();
      expect(appState.allWrongQuestions.length, 1);
      expect(appState.allWrongQuestions.first.id, 'ps_18');

      // Switch back to Memorize Mode (背题模式)
      await tester.tap(find.text('背题模式'));
      await tester.pumpAndSettle();
      expect(appState.decks.first.preferMemorizeMode, isTrue);

      // 3. Navigate Next -> Question 19 (单选题) & Previous -> Question 18
      await tester.tap(find.text('下一题'));
      await tester.pumpAndSettle();
      expect(find.text('19'), findsOneWidget);
      expect(find.text('单选题'), findsOneWidget);

      await tester.tap(find.text('上一题'));
      await tester.pumpAndSettle();
      expect(find.text('18'), findsOneWidget);
      expect(find.text('制药过程事故可体现出哪些特点？'), findsOneWidget);

      // 4. Open AnswerSheetModal and jump to Question 1
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      expect(find.text('共 20 题'), findsOneWidget);

      // Tap question cell "1" inside the modal sheet
      await tester.tap(find.widgetWithText(InkWell, '1').first);
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
      expect(
        find.text('制药工业生产中，下列哪项是间歇式反应工艺最突出的安全风险来源？'),
        findsOneWidget,
      );

      // 5. Test objective single-choice answering in Quiz Mode
      await tester.tap(find.text('答题模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('人工频繁投料、切换品种与非稳态热积累'));
      await tester.pumpAndSettle();
      expect(
        appState.decks.first.questions.first.mastery,
        MasteryStatus.mastered,
      );
    },
  );

  testWidgets(
    'Renders without any RenderFlex overflow across iPhone (390x844) & iPad landscape (1180x820) including side pane and large font scale',
    (tester) async {
      // Phase A: iPhone 390x844 with large 1.3x font scale across all tabs & StudyScreen
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState(
        settings: const AppSettings(
          fontScale: 1.3,
          ipadShowSidePanel: true,
        ),
      );
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Visit ReviewHub and Settings tabs on iPhone
      await tester.tap(find.text('错题·收藏'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('题库'));
      await tester.pumpAndSettle();

      // Enter StudyScreen on iPhone 390x844
      await tester.tap(find.text('制药工程安全与过程控制'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Open Tools sheet on iPhone 390x844
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('学习工具箱'))).pop();
      await tester.pumpAndSettle();

      // Phase B: Resize to iPad Landscape (1180x820) — right split search pane activates!
      tester.view.physicalSize = const Size(1180, 820);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('联网搜题与延伸解析'), findsOneWidget);

      // Test external keyboard shortcuts (ArrowRight & ArrowLeft) on iPad
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('19'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('18'), findsOneWidget);

      // Pop back to HomeShell on iPad 1180x820 and verify NavigationRail + multi-column grid
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Fill-in-the-blank (ps_11) supports per-blank memorize display, synonym auto-grading, wrong tracking, and manual override',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState();
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.tap(find.text('继续背题'));
      await tester.pumpAndSettle();

      // Jump to Question 11 (ps_11 - fillBlank) via AnswerSheetModal
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, '11').first);
      await tester.pumpAndSettle();

      // Memorize mode: per-blank badges & standard answers displayed
      expect(find.text('填空题'), findsOneWidget);
      expect(find.text('参考答案'), findsOneWidget);
      expect(find.text('第 1 空'), findsOneWidget);
      expect(find.text('第 2 空'), findsOneWidget);
      expect(find.text('引导词 / Guide Words'), findsOneWidget);
      expect(find.text('工艺参数'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Quiz Mode -> per-blank inputs + 提交判分 + 直接看答案
      await tester.tap(find.text('答题模式'));
      await tester.pumpAndSettle();
      expect(find.text('提交判分'), findsOneWidget);
      expect(find.text('直接看答案'), findsOneWidget);

      // Test English alias tolerance: "Guide Words" + "工艺参数" -> all correct!
      await tester.enterText(
        find.byKey(const ValueKey('fill_blank_input_ps_11_0')),
        'Guide Words',
      );
      await tester.enterText(
        find.byKey(const ValueKey('fill_blank_input_ps_11_1')),
        '工艺参数',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('提交判分'));
      await tester.pumpAndSettle();

      expect(find.text('全部填对！共 2 空全部正确'), findsOneWidget);
      expect(find.text('✓ 正确'), findsNWidgets(2));
      final ps11AfterCorrect =
          appState.decks.first.questions.firstWhere((q) => q.id == 'ps_11');
      expect(ps11AfterCorrect.mastery, MasteryStatus.mastered);

      // Tap 重做 -> submit wrong answer in blank 1 -> recorded into wrong questions
      await tester.tap(find.text('重做').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('fill_blank_input_ps_11_0')),
        '错误词汇',
      );
      await tester.enterText(
        find.byKey(const ValueKey('fill_blank_input_ps_11_1')),
        '工艺参数',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('提交判分'));
      await tester.pumpAndSettle();

      expect(find.text('答对 1 / 2 空（已记入错题）'), findsOneWidget);
      expect(find.text('✕ 未匹配'), findsOneWidget);
      expect(find.text('✓ 正确'), findsOneWidget);
      final ps11AfterWrong =
          appState.decks.first.questions.firstWhere((q) => q.id == 'ps_11');
      expect(ps11AfterWrong.mastery, MasteryStatus.wrong);
      expect(appState.allWrongQuestions.any((q) => q.id == 'ps_11'), isTrue);

      // Manual override -> 标为已掌握
      await tester.ensureVisible(find.text('标为已掌握'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('标为已掌握'));
      await tester.pumpAndSettle();
      final ps11AfterOverride =
          appState.decks.first.questions.firstWhere((q) => q.id == 'ps_11');
      expect(ps11AfterOverride.mastery, MasteryStatus.mastered);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'True/False (ps_03 & ps_16) renders dual large cards with instant grading and zero overflow at 1.3x font scale',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState(
        settings: const AppSettings(fontScale: 1.3),
      );
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.tap(find.text('继续背题'));
      await tester.pumpAndSettle();

      // Jump to Question 3 (ps_03 - trueFalse, correct = 错误)
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, '3').first);
      await tester.pumpAndSettle();

      // Memorize mode shows dual large cards & highlights correct card
      expect(find.text('判断题'), findsOneWidget);
      expect(find.text('✓ 正确'), findsOneWidget);
      expect(find.text('✕ 错误'), findsOneWidget);
      expect(find.text('正确答案'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Quiz Mode on ps_03: tap wrong card (✓ 正确) first
      await tester.tap(find.text('答题模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tf_card_true')));
      await tester.pumpAndSettle();

      expect(find.text('回答错误（已记入错题）· 正确答案：错误'), findsOneWidget);
      expect(
        appState.decks.first.questions.firstWhere((q) => q.id == 'ps_03').mastery,
        MasteryStatus.wrong,
      );

      // Tap 重做 -> tap right card (✕ 错误)
      await tester.tap(find.text('重做'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tf_card_false')));
      await tester.pumpAndSettle();

      expect(find.text('回答正确！正确答案：错误'), findsOneWidget);
      expect(
        appState.decks.first.questions.firstWhere((q) => q.id == 'ps_03').mastery,
        MasteryStatus.mastered,
      );

      // Jump to Question 16 (ps_16 - trueFalse, correct = 正确)
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, '16').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tf_card_true')));
      await tester.pumpAndSettle();

      expect(find.text('回答正确！正确答案：正确'), findsOneWidget);
      expect(
        appState.decks.first.questions.firstWhere((q) => q.id == 'ps_16').mastery,
        MasteryStatus.mastered,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Essay (ps_20) displays 参考解答 step blocks in memorize & quiz mode with custom self-rating buttons',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState();
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.tap(find.text('继续背题'));
      await tester.pumpAndSettle();

      // Jump to Question 20 (ps_20 - essay)
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, '20').first);
      await tester.pumpAndSettle();

      // Memorize mode: badge 解答题, title 参考解答, step blocks
      expect(find.text('解答题'), findsOneWidget);
      expect(find.text('参考解答'), findsOneWidget);
      expect(find.text('步骤 1：计算最高合成温度 MTSR'), findsOneWidget);
      expect(find.text('步骤 2：对比四个关键温度判定风险情景'), findsOneWidget);

      // Switch to Quiz mode: spacious draft area + 查看参考解答
      await tester.tap(find.text('答题模式'));
      await tester.pumpAndSettle();
      expect(find.text('解题步骤与推导草稿区'), findsOneWidget);
      expect(find.text('查看参考解答'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField),
        'MTSR = 60 + 0.5 * 110 = 115℃',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('查看参考解答'));
      await tester.pumpAndSettle();

      expect(find.text('参考解答'), findsOneWidget);
      expect(find.text('步骤 1：计算最高合成温度 MTSR'), findsOneWidget);
      expect(find.text('未掌握（记入错题）'), findsOneWidget);
      expect(find.text('部分正确（模糊）'), findsOneWidget);
      expect(find.text('完全掌握'), findsOneWidget);

      await tester.ensureVisible(find.text('完全掌握'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('完全掌握'));
      await tester.pumpAndSettle();

      final ps20 =
          appState.decks.first.questions.firstWhere((q) => q.id == 'ps_20');
      expect(ps20.mastery, MasteryStatus.mastered);
      expect(ps20.lastUserText, contains('115'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StudyToolsSheet type filter and StudyQuestionEditorSheet support fillBlank, trueFalse, and essay creation',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = createTestState();
      await tester.pumpWidget(QingTiApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.tap(find.text('继续背题'));
      await tester.pumpAndSettle();

      // 1. Open Tools sheet and filter by 填空题 (1)
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      expect(find.text('按题型专项刷题'), findsOneWidget);
      expect(find.text('全部题型'), findsOneWidget);
      expect(find.text('填空题 (1)'), findsOneWidget);
      expect(find.text('判断题 (3)'), findsOneWidget);
      expect(find.text('解答题 (1)'), findsOneWidget);

      await tester.ensureVisible(find.text('填空题 (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('填空题 (1)'));
      await tester.pumpAndSettle();

      expect(find.text(' / 1'), findsOneWidget);
      expect(find.text('填空题'), findsOneWidget);
      expect(find.text('重置筛选'), findsOneWidget);

      // 2. Filter by 判断题 (3)
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('判断题 (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('判断题 (3)'));
      await tester.pumpAndSettle();
      expect(find.text(' / 3'), findsOneWidget);
      expect(find.text('判断题'), findsOneWidget);

      // 3. Filter by 解答题 (1)
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('解答题 (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('解答题 (1)'));
      await tester.pumpAndSettle();
      expect(find.text(' / 1'), findsOneWidget);
      expect(find.text('解答题'), findsOneWidget);

      // Reset filter back to 20 questions
      await tester.tap(find.text('重置筛选'));
      await tester.pumpAndSettle();
      expect(find.text(' / 20'), findsOneWidget);

      // 4. Create a Fill-in-the-blank question via StudyQuestionEditorSheet
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建题目'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新建题目'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, '填空题'));
      await tester.pumpAndSettle();
      expect(find.text('+ 插入空格 (____)'), findsOneWidget);
      expect(find.text('逐空标准答案'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, '题干内容 *'),
        '放热失控评估需关注',
      );
      await tester.tap(find.text('+ 插入空格 (____)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ 添加一空'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('editor_blank_answer_0')),
        '热累积度|X',
      );
      await tester.enterText(
        find.byKey(const ValueKey('editor_blank_answer_1')),
        '绝热温升',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      final createdFill = appState.decks.first.questions.last;
      expect(createdFill.type, QuestionType.fillBlank);
      expect(createdFill.stem, contains('________'));
      expect(createdFill.blankAnswers, ['热累积度|X', '绝热温升']);
      expect(createdFill.answerText, contains('第 1 空：热累积度|X'));
      expect(createdFill.answerText, contains('第 2 空：绝热温升'));

      // 5. Create a True/False question with big toggle cards
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建题目'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新建题目'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, '判断题'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor_tf_true')), findsOneWidget);
      expect(find.byKey(const ValueKey('editor_tf_false')), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, '题干内容 *'),
        '低闪点溶剂可以敞口高速泵送。',
      );
      await tester.tap(find.byKey(const ValueKey('editor_tf_false')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      final createdTf = appState.decks.first.questions.last;
      expect(createdTf.type, QuestionType.trueFalse);
      expect(createdTf.correctOptionLabels, ['B']);
      expect(createdTf.trueFalseCorrectValue, isFalse);

      // 6. Create an Essay question via StudyQuestionEditorSheet
      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建题目'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新建题目'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, '解答题'));
      await tester.pumpAndSettle();
      expect(
        find.text('参考解答（建议按「步骤 1：...」分段排版）'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, '题干内容 *'),
        '试推导某放热工艺的 MTSR 并给出控制方案。',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '参考解答（建议按「步骤 1：...」分段排版）'),
        '步骤 1：列出计算式\nMTSR = Tp + X × ΔTad。\n\n步骤 2：制定控制措施\n采用限速滴加降低热累积度。',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      final createdEssay = appState.decks.first.questions.last;
      expect(createdEssay.type, QuestionType.essay);
      expect(createdEssay.effectiveAnswerPoints.length, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
