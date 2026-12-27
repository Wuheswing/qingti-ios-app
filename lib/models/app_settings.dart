enum AiProviderPreset {
  deepseek(
    label: 'DeepSeek',
    defaultBaseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
  ),
  gemini(
    label: 'Google Gemini (OpenAI 兼容)',
    defaultBaseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    defaultModel: 'gemini-2.5-flash',
  ),
  siliconflow(
    label: '硅基流动 SiliconFlow',
    defaultBaseUrl: 'https://api.siliconflow.cn/v1',
    defaultModel: 'Qwen/Qwen2.5-72B-Instruct',
  ),
  openai(
    label: 'OpenAI',
    defaultBaseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
  ),
  custom(
    label: '自定义 OpenAI 兼容接口',
    defaultBaseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
  );

  final String label;
  final String defaultBaseUrl;
  final String defaultModel;

  const AiProviderPreset({
    required this.label,
    required this.defaultBaseUrl,
    required this.defaultModel,
  });

  static AiProviderPreset fromString(String raw) {
    for (final p in AiProviderPreset.values) {
      if (p.name == raw) return p;
    }
    return AiProviderPreset.deepseek;
  }
}

enum SearchEnginePreset {
  baidu('百度搜索', 'https://www.baidu.com/s?wd='),
  bing('Bing 搜索', 'https://cn.bing.com/search?q='),
  baike('百度百科', 'https://baike.baidu.com/item/'),
  zhihu('知乎检索', 'https://www.zhihu.com/search?type=content&q='),
  scholar('学术搜索', 'https://xueshu.baidu.com/s?wd=');

  final String label;
  final String queryUrlPrefix;

  const SearchEnginePreset(this.label, this.queryUrlPrefix);

  String buildSearchUrl(String query) =>
      '$queryUrlPrefix${Uri.encodeComponent(query.trim())}';

  static SearchEnginePreset fromString(String raw) {
    for (final e in SearchEnginePreset.values) {
      if (e.name == raw) return e;
    }
    return SearchEnginePreset.baidu;
  }
}

class AppSettings {
  final bool darkMode;
  final double fontScale;
  final bool maskAnswerInMemorize;
  final bool autoNextOnCorrect;
  final bool ipadShowSidePanel;
  final AiProviderPreset aiPreset;
  final String aiBaseUrl;
  final String aiApiKey;
  final String aiModel;
  final SearchEnginePreset defaultSearchEngine;

  const AppSettings({
    this.darkMode = false,
    this.fontScale = 1.0,
    this.maskAnswerInMemorize = false,
    this.autoNextOnCorrect = false,
    this.ipadShowSidePanel = false,
    this.aiPreset = AiProviderPreset.deepseek,
    this.aiBaseUrl = 'https://api.deepseek.com/v1',
    this.aiApiKey = '',
    this.aiModel = 'deepseek-chat',
    this.defaultSearchEngine = SearchEnginePreset.baidu,
  });

  bool get hasAiKey => aiApiKey.trim().isNotEmpty;

  AppSettings copyWith({
    bool? darkMode,
    double? fontScale,
    bool? maskAnswerInMemorize,
    bool? autoNextOnCorrect,
    bool? ipadShowSidePanel,
    AiProviderPreset? aiPreset,
    String? aiBaseUrl,
    String? aiApiKey,
    String? aiModel,
    SearchEnginePreset? defaultSearchEngine,
  }) {
    return AppSettings(
      darkMode: darkMode ?? this.darkMode,
      fontScale: fontScale ?? this.fontScale,
      maskAnswerInMemorize: maskAnswerInMemorize ?? this.maskAnswerInMemorize,
      autoNextOnCorrect: autoNextOnCorrect ?? this.autoNextOnCorrect,
      ipadShowSidePanel: ipadShowSidePanel ?? this.ipadShowSidePanel,
      aiPreset: aiPreset ?? this.aiPreset,
      aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
      aiApiKey: aiApiKey ?? this.aiApiKey,
      aiModel: aiModel ?? this.aiModel,
      defaultSearchEngine: defaultSearchEngine ?? this.defaultSearchEngine,
    );
  }

  Map<String, dynamic> toJson() => {
        'darkMode': darkMode,
        'fontScale': fontScale,
        'maskAnswerInMemorize': maskAnswerInMemorize,
        'autoNextOnCorrect': autoNextOnCorrect,
        'ipadShowSidePanel': ipadShowSidePanel,
        'aiPreset': aiPreset.name,
        'aiBaseUrl': aiBaseUrl,
        'aiApiKey': aiApiKey,
        'aiModel': aiModel,
        'defaultSearchEngine': defaultSearchEngine.name,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final preset = AiProviderPreset.fromString('${json['aiPreset'] ?? ''}');
    return AppSettings(
      darkMode: json['darkMode'] == true,
      fontScale: (json['fontScale'] is num)
          ? (json['fontScale'] as num).toDouble().clamp(0.85, 1.4)
          : 1.0,
      maskAnswerInMemorize: json['maskAnswerInMemorize'] == true,
      autoNextOnCorrect: json['autoNextOnCorrect'] == true,
      ipadShowSidePanel: json['ipadShowSidePanel'] == true,
      aiPreset: preset,
      aiBaseUrl: (json['aiBaseUrl'] ?? preset.defaultBaseUrl).toString(),
      aiApiKey: (json['aiApiKey'] ?? '').toString(),
      aiModel: (json['aiModel'] ?? preset.defaultModel).toString(),
      defaultSearchEngine: SearchEnginePreset.fromString(
        '${json['defaultSearchEngine'] ?? ''}',
      ),
    );
  }
}
