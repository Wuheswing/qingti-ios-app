import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'decks_screen.dart';
import 'import_screen.dart';
import 'review_hub_screen.dart';
import 'settings_screen.dart';
import 'web_hub_screen.dart';

class HomeShell extends StatefulWidget {
  final AppStateController appState;

  const HomeShell({
    super.key,
    required this.appState,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  final Set<int> _visitedTabs = {0};

  void _setTab(int index) {
    final clamped = index.clamp(0, 4);
    setState(() {
      _selectedIndex = clamped;
      _visitedTabs.add(clamped);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final isTablet = AppTheme.isTablet(context);
        final primaryGreen =
            isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
        final barBg =
            isDark ? AppColors.darkBottomBar : AppColors.lightBottomBar;
        final dividerColor =
            isDark ? AppColors.darkDivider : AppColors.divider;

        final pages = <Widget>[
          DecksScreen(
            appState: widget.appState,
            onSwitchTab: _setTab,
          ),
          _visitedTabs.contains(1)
              ? ImportScreen(appState: widget.appState)
              : const SizedBox.shrink(),
          _visitedTabs.contains(2)
              ? WebHubScreen(appState: widget.appState)
              : const SizedBox.shrink(),
          _visitedTabs.contains(3)
              ? ReviewHubScreen(appState: widget.appState)
              : const SizedBox.shrink(),
          _visitedTabs.contains(4)
              ? SettingsScreen(appState: widget.appState)
              : const SizedBox.shrink(),
        ];

        // Cap navigation chrome text scaling slightly so 5-tab bar never clips at 1.4x Dynamic Type
        final navTextScaler = TextScaler.linear(
          widget.appState.settings.fontScale.clamp(0.85, 1.1),
        );

        if (isTablet) {
          return Scaffold(
            body: Row(
              children: [
                MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: navTextScaler,
                  ),
                  child: Container(
                    color: barBg,
                    child: SafeArea(
                      right: false,
                      child: LayoutBuilder(
                        builder: (context, railConstraints) {
                          return SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: railConstraints.maxHeight,
                              ),
                              child: IntrinsicHeight(
                                child: NavigationRail(
                                  backgroundColor: barBg,
                                  selectedIndex: _selectedIndex,
                                  onDestinationSelected: _setTab,
                                  labelType: NavigationRailLabelType.all,
                                  indicatorColor: isDark
                                      ? AppColors.darkAnswerCard
                                      : AppColors.answerCardMint,
                                  selectedIconTheme: IconThemeData(
                                    color: primaryGreen,
                                  ),
                                  selectedLabelTextStyle: TextStyle(
                                    color: primaryGreen,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                  unselectedLabelTextStyle: TextStyle(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                  leading: Padding(
                                    padding: const EdgeInsets.only(
                                      top: 12,
                                      bottom: 16,
                                    ),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: primaryGreen,
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: Text(
                                        '轻',
                                        style: TextStyle(
                                          color: isDark
                                              ? AppColors.darkBackground
                                              : Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                  destinations: const [
                                    NavigationRailDestination(
                                      icon: Icon(Icons.auto_stories_outlined),
                                      selectedIcon:
                                          Icon(Icons.auto_stories_rounded),
                                      label: Text('题库'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.upload_file_outlined),
                                      selectedIcon:
                                          Icon(Icons.upload_file_rounded),
                                      label: Text('导入'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.travel_explore_outlined),
                                      selectedIcon:
                                          Icon(Icons.travel_explore_rounded),
                                      label: Text('网搜'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.bookmarks_outlined),
                                      selectedIcon:
                                          Icon(Icons.bookmarks_rounded),
                                      label: Text('错题·收藏'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.tune_outlined),
                                      selectedIcon: Icon(Icons.tune_rounded),
                                      label: Text('设置'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: pages,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(
            index: _selectedIndex,
            children: pages,
          ),
          bottomNavigationBar: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: navTextScaler),
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: dividerColor, width: 0.8),
                ),
              ),
              child: NavigationBar(
                height: 64,
                backgroundColor: barBg,
                elevation: 0,
                indicatorColor: isDark
                    ? AppColors.darkAnswerCard
                    : AppColors.answerCardMint,
                selectedIndex: _selectedIndex,
                onDestinationSelected: _setTab,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.auto_stories_outlined),
                    selectedIcon: Icon(Icons.auto_stories_rounded),
                    label: '题库',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.upload_file_outlined),
                    selectedIcon: Icon(Icons.upload_file_rounded),
                    label: '导入',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.travel_explore_outlined),
                    selectedIcon: Icon(Icons.travel_explore_rounded),
                    label: '网搜',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bookmarks_outlined),
                    selectedIcon: Icon(Icons.bookmarks_rounded),
                    label: '错题·收藏',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.tune_outlined),
                    selectedIcon: Icon(Icons.tune_rounded),
                    label: '设置',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
