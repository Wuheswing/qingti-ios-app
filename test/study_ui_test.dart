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
}
