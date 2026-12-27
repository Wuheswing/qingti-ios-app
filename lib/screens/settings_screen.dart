import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  final AppStateController appState;

  const SettingsScreen({
    super.key,
    required this.appState,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _baseUrlCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _modelCtrl;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    final s = widget.appState.settings;
    _baseUrlCtrl = TextEditingController(text: s.aiBaseUrl);
    _apiKeyCtrl = TextEditingController(text: s.aiApiKey);
    _modelCtrl = TextEditingController(text: s.aiModel);
  }

  @override
  void dispose() {
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  void _selectAiPreset(AiProviderPreset preset) {
    final current = widget.appState.settings;
    final nextBaseUrl = preset == AiProviderPreset.custom
        ? _baseUrlCtrl.text.trim()
        : preset.defaultBaseUrl;
    final nextModel = preset == AiProviderPreset.custom
        ? _modelCtrl.text.trim()
        : preset.defaultModel;

    _baseUrlCtrl.text = nextBaseUrl;
    _modelCtrl.text = nextModel;

    widget.appState.updateSettings(
      current.copyWith(
        aiPreset: preset,
        aiBaseUrl: nextBaseUrl,
        aiModel: nextModel,
        aiApiKey: _apiKeyCtrl.text.trim(),
      ),
    );
  }

  Future<void> _saveAiConfig() async {
    final current = widget.appState.settings;
    await widget.appState.updateSettings(
      current.copyWith(
        aiBaseUrl: _baseUrlCtrl.text.trim().isEmpty
            ? current.aiPreset.defaultBaseUrl
            : _baseUrlCtrl.text.trim(),
        aiApiKey: _apiKeyCtrl.text.trim(),
        aiModel: _modelCtrl.text.trim().isEmpty
            ? current.aiPreset.defaultModel
            : _modelCtrl.text.trim(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('AI 大模型配置已保存')),
      );
  }

  Future<void> _restoreSampleDeck() async {
    await widget.appState.restoreSampleDeck();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('已恢复内置示例题库《制药工程安全与过程控制》')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final settings = widget.appState.settings;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryGreen =
            isDark ? AppColors.darkPrimaryGreen : AppColors.primaryGreen;
        final surfaceColor =
            isDark ? AppColors.darkSurface : AppColors.lightSurface;
        final dividerColor =
            isDark ? AppColors.darkDivider : AppColors.divider;

        return Scaffold(
          backgroundColor:
              isDark ? AppColors.darkBackground : AppColors.lightBackground,
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
                  children: [
                    Text(
                      '设置与偏好',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Section 1: Eye-care & Study Preferences
                    _SectionHeader(
                      title: '阅读护眼与刷题习惯',
                      icon: Icons.palette_outlined,
                      color: primaryGreen,
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: surfaceColor,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: dividerColor),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile.adaptive(
                            value: settings.darkMode,
                            activeTrackColor: primaryGreen,
                            secondary: const Icon(Icons.dark_mode_outlined),
                            title: const Text('深色夜间模式'),
                            subtitle: const Text('关闭时采用暖米白纸质护眼主题 (#F9F8F3)'),
                            onChanged: (val) => widget.appState.updateSettings(
                              settings.copyWith(darkMode: val),
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.format_size_rounded,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 14),
                                    const Expanded(
                                      child: Text(
                                        '全局字号缩放',
                                        style: TextStyle(fontSize: 16),
                                      ),
                                    ),
                                    Text(
                                      '${(settings.fontScale * 100).round()}%',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: primaryGreen,
                                      ),
                                    ),
                                  ],
                                ),
                                Slider(
                                  value: settings.fontScale.clamp(0.85, 1.35),
                                  min: 0.85,
                                  max: 1.35,
                                  divisions: 10,
                                  activeColor: primaryGreen,
                                  label:
                                      '${(settings.fontScale * 100).round()}%',
                                  onChanged: (val) =>
                                      widget.appState.updateSettings(
                                        settings.copyWith(fontScale: val),
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          SwitchListTile.adaptive(
                            value: settings.maskAnswerInMemorize,
                            activeTrackColor: primaryGreen,
                            secondary:
                                const Icon(Icons.visibility_off_outlined),
                            title: const Text('默认开启遮挡背题（挖空回忆）'),
                            subtitle: const Text('背题模式下先隐藏参考答案，点击或按空格键揭晓'),
                            onChanged: (val) => widget.appState.updateSettings(
                              settings.copyWith(maskAnswerInMemorize: val),
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          SwitchListTile.adaptive(
                            value: settings.autoNextOnCorrect,
                            activeTrackColor: primaryGreen,
                            secondary: const Icon(Icons.fast_forward_outlined),
                            title: const Text('答对自动跳下一题'),
                            subtitle: const Text('答题模式下客观题答对或自评已掌握后自动翻页'),
                            onChanged: (val) => widget.appState.updateSettings(
                              settings.copyWith(autoNextOnCorrect: val),
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          SwitchListTile.adaptive(
                            value: settings.ipadShowSidePanel,
                            activeTrackColor: primaryGreen,
                            secondary:
                                const Icon(Icons.vertical_split_outlined),
                            title: const Text('iPad 横屏常驻右侧检索分栏'),
                            subtitle: const Text('宽屏 (>=920px) 下同屏展示背题卡片与联网解析'),
                            onChanged: (val) => widget.appState.updateSettings(
                              settings.copyWith(ipadShowSidePanel: val),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Section 2: Default Search Engine
                    _SectionHeader(
                      title: '默认联网检索引擎',
                      icon: Icons.travel_explore_rounded,
                      color: primaryGreen,
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: dividerColor),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final engine in SearchEnginePreset.values)
                            ChoiceChip(
                              label: Text(engine.label),
                              selected:
                                  settings.defaultSearchEngine == engine,
                              onSelected: (_) =>
                                  widget.appState.updateSettings(
                                    settings.copyWith(
                                      defaultSearchEngine: engine,
                                    ),
                                  ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Section 3: AI Large Model Interface Config Card
                    _SectionHeader(
                      title: 'AI 大模型接口配置（用于智能出题与深度解析）',
                      icon: Icons.auto_awesome_outlined,
                      color: primaryGreen,
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            '快捷服务商预设',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final preset in AiProviderPreset.values)
                                ChoiceChip(
                                  label: Text(preset.label),
                                  selected: settings.aiPreset == preset,
                                  onSelected: (_) => _selectAiPreset(preset),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _baseUrlCtrl,
                            decoration: const InputDecoration(
                              labelText: 'API Base URL',
                              hintText: 'https://api.deepseek.com/v1',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _apiKeyCtrl,
                            obscureText: _obscureApiKey,
                            decoration: InputDecoration(
                              labelText: 'API Key（保存在本机离线存储）',
                              hintText: 'sk-...',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureApiKey
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                tooltip: _obscureApiKey ? '显示密钥' : '隐藏密钥',
                                onPressed: () {
                                  setState(
                                    () => _obscureApiKey = !_obscureApiKey,
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _modelCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Model 模型名称',
                              hintText: 'deepseek-chat / gemini-2.5-flash',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _saveAiConfig,
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryGreen,
                              foregroundColor: isDark
                                  ? AppColors.darkBackground
                                  : Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            icon: const Icon(Icons.save_outlined, size: 19),
                            label: const Text('保存 AI 配置'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Section 4: Data & Sample Deck Management
                    _SectionHeader(
                      title: '题库数据管理',
                      icon: Icons.storage_rounded,
                      color: primaryGreen,
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: surfaceColor,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: dividerColor),
                      ),
                      child: ListTile(
                        leading: Icon(Icons.restore_rounded, color: primaryGreen),
                        title: const Text('恢复内置示例题库'),
                        subtitle: const Text(
                          '重新载入《制药工程安全与过程控制》20 道精编样题（含第 18 题思考题）',
                        ),
                        trailing: OutlinedButton(
                          onPressed: _restoreSampleDeck,
                          child: const Text('恢复'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: Text(
                        '轻题 QingTi v1.0 · 全面适配 iPhone & iPad 分屏与外接键盘快捷键',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
