import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/question.dart';

/// 联网检索到的单条公开百科或学术文献知识条目
class WebKnowledgeItem {
  final String title;
  final String snippet;
  final String fullContent;
  final String sourceName;
  final String url;

  const WebKnowledgeItem({
    required this.title,
    required this.snippet,
    required this.fullContent,
    required this.sourceName,
    required this.url,
  });

  String get effectiveContent =>
      fullContent.trim().isNotEmpty ? fullContent.trim() : snippet.trim();

  Map<String, dynamic> toJson() => {
        'title': title,
        'snippet': snippet,
        'fullContent': fullContent,
        'sourceName': sourceName,
        'url': url,
      };

  factory WebKnowledgeItem.fromJson(Map<String, dynamic> json) =>
      WebKnowledgeItem(
        title: (json['title'] ?? '').toString().trim(),
        snippet: (json['snippet'] ?? '').toString().trim(),
        fullContent: (json['fullContent'] ?? '').toString().trim(),
        sourceName: (json['sourceName'] ?? '').toString().trim(),
        url: (json['url'] ?? '').toString().trim(),
      );
}

/// 网页链接（URL）智能抓取结果
class FetchedWebArticle {
  final String url;
  final String title;
  final String content;
  final String engine;

  const FetchedWebArticle({
    required this.url,
    required this.title,
    required this.content,
    required this.engine,
  });
}

/// 「轻题」联网检索、网页正文提取与资料智能转题卡核心服务
class WebSearchService {
  final http.Client _client;
  final Duration requestTimeout;

  WebSearchService({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  // ---------------------------------------------------------------------------
  // 1. 题干核心检索词提取
  // ---------------------------------------------------------------------------

  /// 自动剥离常见设问虚词、题号与标点，保留核心专业术语与英文缩写
  static String extractSearchKeywords(String stem) {
    final raw = stem.trim();
    if (raw.isEmpty) return '';

    var text = raw;

    // 去除开头题号与题型标签，如 "1. "、"(1)"、"【单选题】"
    text = text.replaceFirst(
      RegExp(r'^(?:[【\[][^】\]]+[】\]]\s*)?(?:\d+[\.\、\)\s]+|\(\d+\)\s*)?'),
      '',
    );

    // 去除填空下划线
    text = text.replaceAll(RegExp(r'_{2,}|＿{2,}'), ' ');

    // 提取括号中的核心英文缩写（如 MTSR, HAZOP, ISD, HPAPI, SDS, DSC）以便保留
    final acronyms = <String>[];
    for (final m in RegExp(r'[（\(]([A-Za-z0-9\-/Δ]{2,15})[）\)]').allMatches(text)) {
      final token = m.group(1)!.trim();
      if (token.isNotEmpty && !acronyms.contains(token)) {
        acronyms.add(token);
      }
    }

    // 按长度优先剥离常见考试设问套话与虚词短语
    const stopPhrases = <String>[
      '关于下列说法不正确的是',
      '关于下列说法正确的是',
      '下列说法不正确的是',
      '下列说法错误的是',
      '下列说法正确的是',
      '下列叙述不正确的是',
      '下列叙述错误的是',
      '下列叙述正确的是',
      '以下说法不正确的是',
      '以下说法错误的是',
      '以下说法正确的是',
      '下列哪一项不属于',
      '下列哪项不属于',
      '以下哪项不属于',
      '下列哪些属于',
      '以下哪些属于',
      '下列哪一项是',
      '下列哪项是',
      '以下哪项是',
      '下列哪一项',
      '下列哪项',
      '下列哪些',
      '以下哪项',
      '以下哪些',
      '可体现出哪些',
      '体现出哪些',
      '主要包括哪些',
      '通常遵循哪些',
      '通常包括哪些',
      '主要有哪些',
      '包括哪些',
      '具有哪些',
      '遵循哪些',
      '属于哪些',
      '通常判定为',
      '名词解释',
      '请简述',
      '请论述',
      '请分析',
      '请说明',
      '试分析',
      '试论述',
      '试说明',
      '简述',
      '试述',
      '论述',
      '浅谈',
      '何谓',
      '什么是',
      '为什么',
      '为何',
      '如何理解',
      '如何',
      '怎样',
      '有哪些',
      '是什么',
      '指的是',
      '是指',
      '最突出的',
      '最有效的',
      '最主要的',
      '最重要的',
      '最常用的',
      '组成部分',
      '多少小时',
      '多少',
      '应为',
      '的是',
      '之中',
    ];

    for (final phrase in stopPhrases) {
      text = text.replaceAll(phrase, ' ');
    }

    // 将标点符号统一替换为空格
    text = text.replaceAll(
      RegExp(r'[？?。，,、；;：:“”"‘’\(\)（）【】\[\]《》<>—\-\s]+'),
      ' ',
    );

    final rawSegments = text
        .split(' ')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // 清理单字虚词与首尾助词（如“在...中”、“的”）
    const singleStopChars = {
      '的',
      '了',
      '呢',
      '吗',
      '吧',
      '与',
      '及',
      '和',
      '或',
      '在',
      '中',
      '对',
      '为',
      '以',
      '就',
      '都',
      '仍',
      '也',
    };

    final cleanedSegments = <String>[];
    for (var seg in rawSegments) {
      seg = seg.replaceFirst(RegExp(r'^[在当从对由把将按据]+'), '');
      seg = seg.replaceFirst(RegExp(r'[中的里上内时后前下]+$'), '');
      // 拆分句内较强的连接虚词如 "是以"、"所导致的"
      final subParts = seg
          .split(RegExp(r'(?:是以|所导致的|所引起的|用来|用于|通常|一般)'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);
      for (var sub in subParts) {
        sub = sub.replaceFirst(RegExp(r'^的+'), '').replaceFirst(RegExp(r'的+$'), '');
        if (sub.isEmpty) continue;
        if (sub.length == 1 && singleStopChars.contains(sub)) continue;
        if (!cleanedSegments.contains(sub)) {
          cleanedSegments.add(sub);
        }
      }
    }

    // 确保核心缩写保留在结果中
    for (final ac in acronyms) {
      final alreadyIncluded = cleanedSegments.any(
        (s) => s.toLowerCase() == ac.toLowerCase() || s.contains(ac),
      );
      if (!alreadyIncluded) {
        cleanedSegments.add(ac);
      }
    }

    if (cleanedSegments.isEmpty) {
      final fallback = raw
          .replaceAll(RegExp(r'[？?。，,、；;：:“”"（）\(\)【】\[\]\s]+'), ' ')
          .trim();
      return fallback.length > 32 ? fallback.substring(0, 32).trim() : fallback;
    }

    // 控制检索词总长度精炼在约 30 字以内，避免长句导致搜索引擎/百科零命中
    final selected = <String>[];
    var totalLen = 0;
    for (final seg in cleanedSegments) {
      final segClean = seg.length > 18 ? seg.substring(0, 18) : seg;
      if (selected.isNotEmpty && totalLen + 1 + segClean.length > 30) {
        // 若是核心英文缩写且不超长过多，仍优先带上
        if (acronyms.contains(segClean) && totalLen + 1 + segClean.length <= 36) {
          selected.add(segClean);
          totalLen += 1 + segClean.length;
        }
        continue;
      }
      selected.add(segClean);
      totalLen += (selected.length == 1 ? 0 : 1) + segClean.length;
    }

    return selected.join(' ').trim();
  }

  // ---------------------------------------------------------------------------
  // 2. 免 Key 多源实时联网知识检索（兼容 iOS 原生 HTTP 与 Web CORS）
  // ---------------------------------------------------------------------------

  /// 并发检索中文维基百科、OpenAlex 学术文献库与英文维基百科补充源，合并去重
  Future<List<WebKnowledgeItem>> searchPublicKnowledge(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];

    // 并发执行三路支持 Access-Control-Allow-Origin: * 的公开权威知识源检索
    final results = await Future.wait<List<WebKnowledgeItem>>([
      _safeRun(() => _searchWikipedia(cleanQuery, lang: 'zh', limit: 5)),
      _safeRun(() => _searchOpenAlex(cleanQuery, limit: 5)),
      _safeRun(() => _searchWikipedia(cleanQuery, lang: 'en', limit: 3)),
    ]);

    final zhWiki = results[0];
    final openAlex = results[1];
    final enWiki = results[2];

    final merged = <WebKnowledgeItem>[];
    final seenUrls = <String>{};
    final seenTitles = <String>{};

    void addUnique(WebKnowledgeItem item) {
      final titleKey = item.title.trim().toLowerCase();
      final urlKey = item.url.trim().toLowerCase();
      if (titleKey.isEmpty) return;
      if (urlKey.isNotEmpty && seenUrls.contains(urlKey)) return;
      if (seenTitles.contains(titleKey)) return;
      if (urlKey.isNotEmpty) seenUrls.add(urlKey);
      seenTitles.add(titleKey);
      merged.add(item);
    }

    for (final item in zhWiki) {
      addUnique(item);
    }
    for (final item in openAlex) {
      addUnique(item);
    }
    // 当中文百科词条较少（< 3 条）或总结果不足时，自动补充英文/跨语种百科摘要
    if (zhWiki.length < 3 || merged.length < 5) {
      for (final item in enWiki) {
        addUnique(item);
      }
    }

    return merged;
  }

  Future<List<WebKnowledgeItem>> _safeRun(
    Future<List<WebKnowledgeItem>> Function() task,
  ) async {
    try {
      return await task().timeout(requestTimeout);
    } catch (_) {
      return const [];
    }
  }

  Future<List<WebKnowledgeItem>> _searchWikipedia(
    String query, {
    required String lang,
    int limit = 5,
  }) async {
    var searchItems = await _queryWikipediaSearchList(
      query,
      lang: lang,
      limit: limit,
    );

    // 若多词组合在百科中零命中，回退尝试首个核心词组提升召回率
    if (searchItems.isEmpty && query.contains(' ')) {
      final parts = query
          .split(RegExp(r'\s+'))
          .where((p) => p.trim().length >= 2)
          .toList();
      if (parts.isNotEmpty && parts.first != query) {
        searchItems = await _queryWikipediaSearchList(
          parts.first,
          lang: lang,
          limit: limit,
        );
      }
    }

    if (searchItems.isEmpty) return const [];

    final pageIds = <String>[];
    for (final hit in searchItems) {
      final id = hit['pageid']?.toString() ?? '';
      if (id.isNotEmpty && !pageIds.contains(id)) {
        pageIds.add(id);
      }
    }

    final extractsByPageId = <String, String>{};
    if (pageIds.isNotEmpty) {
      final extractUri = Uri.https('$lang.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'prop': 'extracts',
        'exintro': '1',
        'explaintext': '1',
        'pageids': pageIds.join('|'),
        'utf8': '1',
        'format': 'json',
        'origin': '*',
      });

      final extractResp = await _client.get(extractUri);
      if (extractResp.statusCode == 200) {
        final decoded = jsonDecode(_decodeUtf8(extractResp)) as Map<String, dynamic>;
        final pages = (decoded['query'] as Map?)?['pages'];
        if (pages is Map) {
          for (final entry in pages.entries) {
            final pageMap = entry.value;
            if (pageMap is Map) {
              final pid = (pageMap['pageid'] ?? entry.key).toString();
              final extract = _cleanInlineWhitespace(
                (pageMap['extract'] ?? '').toString(),
                preserveNewlines: true,
              );
              if (extract.isNotEmpty) {
                extractsByPageId[pid] = extract;
              }
            }
          }
        }
      }
    }

    final sourceLabel = lang == 'zh' ? '维基百科 (中文)' : 'Wikipedia (EN)';
    final items = <WebKnowledgeItem>[];

    for (final hit in searchItems) {
      final title = (hit['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final pid = (hit['pageid'] ?? '').toString();
      final rawSnippetHtml = (hit['snippet'] ?? '').toString();
      final cleanHitSnippet = _stripHtmlFragment(rawSnippetHtml);
      final extract = extractsByPageId[pid] ?? '';

      final fullContent = extract.isNotEmpty ? extract : cleanHitSnippet;
      if (fullContent.isEmpty) continue;

      final snippet = _summarizeSnippet(
        extract.isNotEmpty ? extract : cleanHitSnippet,
        maxChars: 150,
      );
      final encodedTitle = Uri.encodeComponent(title.replaceAll(' ', '_'));
      final articleUrl = 'https://$lang.wikipedia.org/wiki/$encodedTitle';

      items.add(
        WebKnowledgeItem(
          title: title,
          snippet: snippet,
          fullContent: fullContent,
          sourceName: sourceLabel,
          url: articleUrl,
        ),
      );
    }

    return items;
  }

  Future<List<Map<String, dynamic>>> _queryWikipediaSearchList(
    String srsearch, {
    required String lang,
    required int limit,
  }) async {
    final searchUri = Uri.https('$lang.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'list': 'search',
      'srsearch': srsearch,
      'srlimit': '$limit',
      'utf8': '1',
      'format': 'json',
      'origin': '*',
    });

    final resp = await _client.get(searchUri);
    if (resp.statusCode != 200) return const [];
    final decoded = jsonDecode(_decodeUtf8(resp));
    if (decoded is! Map) return const [];
    final rawList = (decoded['query'] as Map?)?['search'];
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  Future<List<WebKnowledgeItem>> _searchOpenAlex(
    String query, {
    int limit = 5,
  }) async {
    final uri = Uri.https('api.openalex.org', '/works', {
      'search': query,
      'per-page': '$limit',
    });

    final resp = await _client.get(uri);
    if (resp.statusCode != 200) return const [];

    final decoded = jsonDecode(_decodeUtf8(resp));
    if (decoded is! Map) return const [];
    final rawResults = decoded['results'];
    if (rawResults is! List) return const [];

    final items = <WebKnowledgeItem>[];
    for (final rawWork in rawResults.whereType<Map>()) {
      final work = Map<String, dynamic>.from(rawWork);
      final title = _stripHtmlFragment(
        (work['display_name'] ?? work['title'] ?? '').toString(),
      );
      if (title.isEmpty) continue;

      final year = work['publication_year'];
      final primaryLoc = work['primary_location'] as Map?;
      final sourceMap = primaryLoc?['source'] as Map?;
      final journalName = (sourceMap?['display_name'] ?? '').toString().trim();

      // 提取作者列表（最多前 3 位）
      final authors = <String>[];
      final rawAuthorships = work['authorships'];
      if (rawAuthorships is List) {
        for (final a in rawAuthorships.whereType<Map>().take(3)) {
          final name = ((a['author'] as Map?)?['display_name'] ?? '')
              .toString()
              .trim();
          if (name.isNotEmpty) authors.add(name);
        }
      }

      // 还原 OpenAlex abstract_inverted_index 为可读摘要文本
      final inverted = work['abstract_inverted_index'];
      final abstractText = inverted is Map
          ? reconstructOpenAlexAbstract(Map<String, dynamic>.from(inverted))
          : '';

      // 提取 DOI 或落地页 URL
      final rawDoi = (work['doi'] ?? '').toString().trim();
      final landingUrl = (primaryLoc?['landing_page_url'] ?? '').toString().trim();
      final openAlexId = (work['id'] ?? '').toString().trim();
      String resolvedUrl = '';
      if (rawDoi.isNotEmpty) {
        resolvedUrl = rawDoi.startsWith('http') ? rawDoi : 'https://doi.org/$rawDoi';
      } else if (landingUrl.isNotEmpty) {
        resolvedUrl = landingUrl;
      } else {
        resolvedUrl = openAlexId;
      }

      // 构建文献元信息前缀与完整内容
      final metaParts = <String>[];
      if (journalName.isNotEmpty) metaParts.add('来源期刊：$journalName');
      if (year != null) metaParts.add('发表年份：$year');
      if (authors.isNotEmpty) metaParts.add('作者：${authors.join(', ')}');

      // 若该文献无开放摘要，补充主题概念标签
      String fallbackConceptLine = '';
      if (abstractText.isEmpty) {
        final concepts = <String>[];
        final rawTopics = work['topics'] ?? work['concepts'];
        if (rawTopics is List) {
          for (final c in rawTopics.whereType<Map>().take(5)) {
            final cname = (c['display_name'] ?? '').toString().trim();
            if (cname.isNotEmpty) concepts.add(cname);
          }
        }
        if (concepts.isNotEmpty) {
          fallbackConceptLine = '相关研究主题：${concepts.join(' · ')}';
        }
      }

      final fullBuffer = StringBuffer();
      if (metaParts.isNotEmpty) {
        fullBuffer.writeln(metaParts.join(' ｜ '));
      }
      if (abstractText.isNotEmpty) {
        fullBuffer.write(abstractText);
      } else if (fallbackConceptLine.isNotEmpty) {
        fullBuffer.write(fallbackConceptLine);
      } else {
        fullBuffer.write('学术文献条目：$title');
      }

      final fullContent = fullBuffer.toString().trim();
      final snippetSource =
          abstractText.isNotEmpty ? abstractText : fullContent;
      final snippet = _summarizeSnippet(snippetSource, maxChars: 160);
      final sourceLabel =
          year != null ? 'OpenAlex 学术 ($year)' : 'OpenAlex 学术文献';

      items.add(
        WebKnowledgeItem(
          title: title,
          snippet: snippet,
          fullContent: fullContent,
          sourceName: sourceLabel,
          url: resolvedUrl,
        ),
      );
    }

    return items;
  }

  /// 将 OpenAlex 的 `abstract_inverted_index` 还原为自然可读的摘要段落
  static String reconstructOpenAlexAbstract(
    Map<String, dynamic>? invertedIndex,
  ) {
    if (invertedIndex == null || invertedIndex.isEmpty) return '';

    final positions = <int, String>{};
    for (final entry in invertedIndex.entries) {
      final token = entry.key.trim();
      if (token.isEmpty) continue;
      final indices = entry.value;
      if (indices is List) {
        for (final rawPos in indices) {
          final pos = rawPos is int ? rawPos : int.tryParse('$rawPos');
          if (pos != null && pos >= 0 && pos < 20000) {
            positions[pos] = token;
          }
        }
      }
    }

    if (positions.isEmpty) return '';
    final sortedKeys = positions.keys.toList()..sort();

    final buffer = StringBuffer();
    String? prevToken;
    for (final idx in sortedKeys) {
      final word = positions[idx]!;
      if (prevToken != null) {
        if (_needsSpaceBetween(prevToken, word)) {
          buffer.write(' ');
        }
      }
      buffer.write(word);
      prevToken = word;
    }

    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool _needsSpaceBetween(String left, String right) {
    if (left.isEmpty || right.isEmpty) return false;
    final cjkOrFullPunct = RegExp(
      r'[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]$',
    );
    final startsWithCjkOrPunct = RegExp(
      r'^[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef,.;:?!\)\]]',
    );
    if (cjkOrFullPunct.hasMatch(left) &&
        RegExp(r'^[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]').hasMatch(right)) {
      return false;
    }
    if (startsWithCjkOrPunct.hasMatch(right) &&
        RegExp(r'^[,.;:?!\)\]\u3000-\u303f\uff00-\uffef]').hasMatch(right)) {
      return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // 3. 网页链接（URL）正文智能双引擎抓取
  // ---------------------------------------------------------------------------

  /// 自动补全 `https://` 并校验 URL 合法性
  static String normalizeWebUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('请输入网页链接（URL）');
    }

    // 支持从带标题分享文本中提取 URL
    final embeddedMatch = RegExp(r'https?://[^\s<>"]+').firstMatch(trimmed);
    if (embeddedMatch != null) {
      trimmed = embeddedMatch.group(0)!;
    } else if (!trimmed.startsWith('http://') &&
        !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.trim().isEmpty ||
        (!uri.host.contains('.') && uri.host != 'localhost')) {
      throw const FormatException('链接格式无效，请输入正确的网址（例如 https://zh.wikipedia.org/...）');
    }

    return uri.toString();
  }

  /// 双引擎网页正文抓取：
  /// 1. 优先尝试支持 CORS 与动态渲染净化的 `https://r.jina.ai/$url`
  /// 2. 若超时或受限，自动回退直接 `http.get` + `extractReadableTextFromHtml`
  Future<FetchedWebArticle> fetchWebPageArticle(String rawUrl) async {
    final normalizedUrl = normalizeWebUrl(rawUrl);

    // 引擎一：Jina Reader 动态净化引擎（原生支持 CORS）
    try {
      final jinaUri = Uri.parse('https://r.jina.ai/$normalizedUrl');
      final jinaResp = await _client
          .get(jinaUri, headers: const {'Accept': 'text/plain'})
          .timeout(requestTimeout);

      if (jinaResp.statusCode == 200) {
        final rawText = _decodeUtf8(jinaResp);
        final parsed = _parseJinaReaderOutput(rawText, normalizedUrl);
        if (parsed != null && parsed.content.length >= 30) {
          return parsed;
        }
      }
    } catch (_) {
      // 自动进入第二引擎回退
    }

    // 引擎二：直接 HTTP 请求 + 纯 Dart HTML 正文净化提取器
    final directUri = Uri.parse(normalizedUrl);
    final directResp = await _client
        .get(directUri, headers: const {'Accept': 'text/html,application/xhtml+xml,*/*'})
        .timeout(requestTimeout);

    if (directResp.statusCode < 200 || directResp.statusCode >= 400) {
      throw Exception('目标网页请求失败（HTTP ${directResp.statusCode}）');
    }

    final bodyText = _decodeUtf8(directResp);
    final contentType = (directResp.headers['content-type'] ?? '').toLowerCase();

    if (contentType.contains('text/plain') && !bodyText.contains('<html')) {
      final cleanPlain = _normalizeMultilineText(bodyText);
      if (cleanPlain.isEmpty) {
        throw Exception('未能从目标链接提取到有效文本内容');
      }
      return FetchedWebArticle(
        url: normalizedUrl,
        title: _deriveTitleFromTextOrUrl(cleanPlain, normalizedUrl),
        content: cleanPlain,
        engine: '纯文本直读引擎',
      );
    }

    final extracted = extractArticleFromHtml(
      bodyText,
      sourceUrl: normalizedUrl,
    );
    if (extracted.content.trim().isEmpty) {
      throw Exception('网页加载成功，但未能提取到有效正文（该页面可能依赖登录或纯客户端渲染）');
    }

    return FetchedWebArticle(
      url: normalizedUrl,
      title: extracted.title,
      content: extracted.content,
      engine: 'HTML 智能正文提取器',
    );
  }

  FetchedWebArticle? _parseJinaReaderOutput(String raw, String sourceUrl) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 过滤 Jina 返回上游 403/404 报错页且无正文的情况
    if (trimmed.startsWith('Warning: Target URL returned error') &&
        trimmed.length < 220) {
      return null;
    }

    String title = '';
    var body = trimmed;

    final titleMatch = RegExp(r'^Title:\s*(.+)$', multiLine: true).firstMatch(body);
    if (titleMatch != null) {
      title = titleMatch.group(1)!.trim();
    }

    final markerIdx = body.indexOf('Markdown Content:');
    if (markerIdx >= 0) {
      body = body.substring(markerIdx + 'Markdown Content:'.length).trim();
    } else {
      // 剔除 Jina 头部元信息行
      final lines = body.split('\n');
      final filtered = <String>[];
      var skippingHeader = true;
      for (final line in lines) {
        final l = line.trim();
        if (skippingHeader &&
            (l.startsWith('Title:') ||
                l.startsWith('URL Source:') ||
                l.startsWith('Published Time:') ||
                l.startsWith('Warning:') ||
                l.isEmpty)) {
          continue;
        }
        skippingHeader = false;
        filtered.add(line);
      }
      body = filtered.join('\n').trim();
    }

    // 清理纯装饰性 Markdown 图片链接，保留标题层级、列表和正文文本
    body = body.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]+\)'), '');
    // 将 Markdown 超链接 [文字](链接) 简化为干净可读的 文字
    body = body.replaceAllMapped(
      RegExp(r'\[([^\[\]]+)\]\(https?://[^)\s]+\)'),
      (m) => m.group(1)!.trim(),
    );

    final cleanedBody = _normalizeMultilineText(body);
    if (cleanedBody.isEmpty) return null;

    final resolvedTitle = title.isNotEmpty
        ? title
        : _deriveTitleFromTextOrUrl(cleanedBody, sourceUrl);

    return FetchedWebArticle(
      url: sourceUrl,
      title: resolvedTitle,
      content: cleanedBody,
      engine: 'Jina Reader 净化引擎',
    );
  }

  /// 纯 Dart HTML 正文净化提取器：
  /// 剔除 `script, style, nav, footer, header, aside, noscript, svg`，
  /// 优先定位 `article` / `main` 或高文本密度块，保留 `h1~h4` 标题层级与列表/段落结构
  static String extractReadableTextFromHtml(
    String htmlContent, {
    String sourceUrl = '',
  }) {
    return extractArticleFromHtml(htmlContent, sourceUrl: sourceUrl).content;
  }

  /// 同时提取 HTML 标题与结构化正文
  static ({String title, String content}) extractArticleFromHtml(
    String htmlContent, {
    String sourceUrl = '',
  }) {
    if (htmlContent.trim().isEmpty) {
      return (title: _fallbackTitleFromUrl(sourceUrl), content: '');
    }

    final document = html_parser.parse(htmlContent);

    // 1. 提取网页标题（优先 og:title -> h1 -> title）
    String pageTitle = '';
    final ogTitle = document
        .querySelector('meta[property="og:title"]')
        ?.attributes['content']
        ?.trim();
    if (ogTitle != null && ogTitle.isNotEmpty) {
      pageTitle = ogTitle;
    }
    if (pageTitle.isEmpty) {
      pageTitle = document.querySelector('title')?.text.trim() ?? '';
      // 去除常见的网站尾缀如 " - 维基百科，自由的百科全书"
      pageTitle = pageTitle
          .split(RegExp(r'\s*[\-—_|｜]\s*'))
          .first
          .trim();
    }

    // 2. 彻底移除噪音标签节点
    const noiseSelectors = [
      'script',
      'style',
      'nav',
      'footer',
      'header',
      'aside',
      'noscript',
      'svg',
      'iframe',
      'form',
      'button',
      'canvas',
      'template',
      '[role="navigation"]',
      '[role="banner"]',
      '[role="contentinfo"]',
      '.mw-editsection',
      '.reference',
      '.reflist',
      '.navbox',
    ];
    for (final selector in noiseSelectors) {
      for (final el in document.querySelectorAll(selector)) {
        el.remove();
      }
    }

    if (pageTitle.isEmpty) {
      pageTitle = document.querySelector('h1')?.text.trim() ?? '';
    }

    // 3. 优先定位 <article>、<main> 或高文本密度容器
    dom.Element? root = _pickBestContentRoot(document);
    if (root == null) {
      return (
        title: pageTitle.isNotEmpty
            ? pageTitle
            : _fallbackTitleFromUrl(sourceUrl),
        content: '',
      );
    }

    // 4. 递归序列化为保留 h1~h4 层级、列表与段落结构的干净 Markdown/文本
    final blocks = <String>[];
    _collectStructuredBlocks(root, blocks);

    // 去重连续重复行并规范化空白
    final deduped = <String>[];
    String? prev;
    for (final rawBlock in blocks) {
      final cleaned = rawBlock.trim();
      if (cleaned.isEmpty) continue;
      if (cleaned == prev) continue;
      deduped.add(cleaned);
      prev = cleaned;
    }

    var content = _normalizeMultilineText(deduped.join('\n\n'));
    if (content.isEmpty) {
      content = _normalizeMultilineText(root.text);
    }

    final finalTitle = pageTitle.isNotEmpty
        ? _cleanInlineWhitespace(pageTitle)
        : _deriveTitleFromTextOrUrl(content, sourceUrl);

    return (title: finalTitle, content: content);
  }

  static dom.Element? _pickBestContentRoot(dom.Document document) {
    final body = document.body ?? document.documentElement;
    if (body == null) return null;

    // 优先检查语义化正文容器
    const preferredSelectors = [
      'article',
      'main',
      '[role="main"]',
      '#mw-content-text',
      '.article-content',
      '.post-content',
      '.entry-content',
      '.markdown-body',
      '#content',
    ];

    for (final sel in preferredSelectors) {
      final candidates = document.querySelectorAll(sel);
      dom.Element? bestMatch;
      var bestLen = 0;
      for (final c in candidates) {
        final len = _cleanInlineWhitespace(c.text).length;
        if (len > bestLen) {
          bestLen = len;
          bestMatch = c;
        }
      }
      if (bestMatch != null && bestLen >= 40) {
        return bestMatch;
      }
    }

    // 回退：基于文本密度评分选择最佳块级容器
    dom.Element bestNode = body;
    double bestScore = _scoreElementDensity(body);

    for (final candidate in body.querySelectorAll('div, section, td')) {
      final textLen = _cleanInlineWhitespace(candidate.text).length;
      if (textLen < 60) continue;
      final score = _scoreElementDensity(candidate);
      if (score > bestScore) {
        bestScore = score;
        bestNode = candidate;
      }
    }

    return bestNode;
  }

  static double _scoreElementDensity(dom.Element element) {
    final totalText = _cleanInlineWhitespace(element.text);
    if (totalText.isEmpty) return 0;

    var linkTextLen = 0;
    for (final a in element.querySelectorAll('a')) {
      linkTextLen += _cleanInlineWhitespace(a.text).length;
    }

    final paragraphCount = element.querySelectorAll('p, li').length;
    final headingCount = element.querySelectorAll('h1, h2, h3, h4').length;
    final linkRatio = (linkTextLen / totalText.length).clamp(0.0, 0.95);

    return totalText.length * (1.0 - linkRatio * 0.75) +
        paragraphCount * 28.0 +
        headingCount * 35.0;
  }

  static const Set<String> _blockTags = {
    'article',
    'main',
    'section',
    'div',
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'ul',
    'ol',
    'li',
    'blockquote',
    'pre',
    'table',
    'thead',
    'tbody',
    'tr',
    'dl',
    'dt',
    'dd',
  };

  static void _collectStructuredBlocks(dom.Node node, List<String> out) {
    if (node is dom.Text) {
      final t = _cleanInlineWhitespace(node.text);
      if (t.isNotEmpty) {
        out.add(t);
      }
      return;
    }

    if (node is! dom.Element) return;
    final tag = (node.localName ?? '').toLowerCase();

    switch (tag) {
      case 'h1':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('# $t');
        return;
      case 'h2':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('## $t');
        return;
      case 'h3':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('### $t');
        return;
      case 'h4':
      case 'h5':
      case 'h6':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('#### $t');
        return;
      case 'li':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('- $t');
        return;
      case 'dt':
        final t = _cleanInlineWhitespace(node.text);
        if (t.isNotEmpty) out.add('### $t');
        return;
      case 'dd':
      case 'p':
      case 'blockquote':
        final t = _extractInlineWithBreaks(node);
        if (t.isNotEmpty) out.add(t);
        return;
      case 'pre':
        final t = node.text.trim();
        if (t.isNotEmpty) out.add(t);
        return;
      case 'tr':
        final cells = node
            .querySelectorAll('th, td')
            .map((c) => _cleanInlineWhitespace(c.text))
            .where((c) => c.isNotEmpty)
            .toList();
        if (cells.isNotEmpty) {
          out.add(cells.join(' ： '));
        }
        return;
      case 'ul':
      case 'ol':
        final listLines = <String>[];
        var index = 1;
        for (final child in node.children) {
          if ((child.localName ?? '').toLowerCase() == 'li') {
            final t = _cleanInlineWhitespace(child.text);
            if (t.isNotEmpty) {
              listLines.add(tag == 'ol' ? '$index. $t' : '- $t');
              index++;
            }
          }
        }
        if (listLines.isNotEmpty) {
          out.add(listLines.join('\n'));
        }
        return;
    }

    // 若容器不含子块级元素，则作为单个自然段输出；否则继续向下递归
    final hasBlockChild = node.children.any(
      (c) => _blockTags.contains((c.localName ?? '').toLowerCase()),
    );
    if (!hasBlockChild) {
      final t = _extractInlineWithBreaks(node);
      if (t.isNotEmpty) out.add(t);
      return;
    }

    for (final child in node.nodes) {
      _collectStructuredBlocks(child, out);
    }
  }

  static String _extractInlineWithBreaks(dom.Element element) {
    final buf = StringBuffer();
    void walk(dom.Node n) {
      if (n is dom.Text) {
        buf.write(n.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' '));
      } else if (n is dom.Element) {
        final tag = (n.localName ?? '').toLowerCase();
        if (tag == 'br') {
          buf.write('\n');
        } else {
          for (final c in n.nodes) {
            walk(c);
          }
        }
      }
    }

    walk(element);
    return buf
        .toString()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .join('\n');
  }

  // ---------------------------------------------------------------------------
  // 4. AI 联网增强解析与网页资料转题卡
  // ---------------------------------------------------------------------------

  /// 结合检索到的网络背景资料与当前题目，生成「深度考点剖析 + 助记口诀 + 易混辨析」。
  /// 若未配置 API Key（或接口不可达），则基于检索结果与题目结构生成清晰的本地知识速览。
  Future<String> generateAiQuestionInsight(
    Question question,
    List<WebKnowledgeItem> webContext,
    AppSettings settings,
  ) async {
    if (settings.hasAiKey) {
      try {
        final contextSnippet = webContext.isEmpty
            ? '（暂无外部检索条目，请基于学科权威知识解析）'
            : webContext
                .take(4)
                .map(
                  (w) => '- [${w.sourceName}] ${w.title}：${w.snippet}',
                )
                .join('\n');

        final optionsBlock = question.options.isEmpty
            ? ''
            : '\n选项：\n${question.options.map((o) => '${o.label}. ${o.text}').join('\n')}';

        final systemPrompt =
            '你是「轻题」专业考试辅导名师。请结合题目信息与联网检索背景资料，输出简洁高价值的中文备考讲解，严格包含以下三个板块：\n'
            '【深度考点剖析】讲清底层机理与得分逻辑；\n'
            '【助记口诀】提炼朗朗上口的记忆口诀或关键词串记；\n'
            '【易混辨析】指出常见干扰项、认知误区或延伸考法。\n'
            '控制在 350 字左右，条理清晰，直接输出正文。';

        final userPrompt =
            '题型：${question.type.label}\n'
            '章节：${question.chapter}\n'
            '题干：${question.stem}$optionsBlock\n'
            '参考答案：${question.displayAnswerSummary}\n'
            '原有解析：${question.explanation}\n\n'
            '联网检索参考资料：\n$contextSnippet';

        final aiReply = await _callOpenAiChatCompletion(
          settings: settings,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          timeout: const Duration(seconds: 25),
        );
        if (aiReply.trim().isNotEmpty) {
          return aiReply.trim();
        }
      } catch (_) {
        // 接口异常时优雅降级至本地结构化知识速览
        return '${_buildLocalStructuredInsight(question, webContext)}\n\n（注：AI 接口暂时无法连接，已自动为您生成本地结构化速览）';
      }
    }

    return _buildLocalStructuredInsight(question, webContext);
  }

  static String _buildLocalStructuredInsight(
    Question question,
    List<WebKnowledgeItem> webContext,
  ) {
    final buf = StringBuffer();
    final keywords = extractSearchKeywords(question.stem);
    final points = question.effectiveAnswerPoints;

    buf.writeln('【深度考点剖析】');
    buf.writeln('• 核心检索词：${keywords.isEmpty ? question.stem : keywords}');
    if (question.explanation.trim().isNotEmpty) {
      buf.writeln('• 命题核心：${question.explanation.trim()}');
    } else if (points.isNotEmpty) {
      buf.writeln(
        '• 答题结构：本题共包含 ${points.length} 个核心得分维度，建议按「总括关键词 + 具体机理/措施」分点作答。',
      );
    } else {
      buf.writeln('• 标准答案要点：${question.displayAnswerSummary}');
    }

    buf.writeln('\n【助记口诀与速记骨架】');
    if (points.isNotEmpty) {
      final titles = points.map((p) => p.title.trim()).where((t) => t.isNotEmpty).toList();
      final initials = titles.map((t) => t.charactersSafeFirst).join('');
      buf.writeln('• 骨架串联：${titles.join(' → ')}');
      if (initials.length >= 2) {
        buf.writeln('• 首字速记：「$initials」（共 ${titles.length} 点，背诵时先想骨架再展开细节）');
      }
    } else if (question.type.isObjective && question.options.isNotEmpty) {
      final rightSet =
          question.correctOptionLabels.map((e) => e.trim().toUpperCase()).toSet();
      final rightTexts = question.options
          .where((o) => rightSet.contains(o.label.trim().toUpperCase()))
          .map((o) => '${o.label}.${o.text}')
          .toList();
      if (rightTexts.isNotEmpty) {
        buf.writeln('• 正选锚定：重点记忆 ${rightTexts.join('；')}');
      } else {
        buf.writeln('• 关键词锚定：抓住「$keywords」核心定义边界与适用前提。');
      }
    } else {
      buf.writeln('• 关键词锚定：围绕「$keywords」拆解“定义—机理—防控/应用”三步记忆。');
    }

    buf.writeln('\n【易混辨析与联网延伸】');
    if (webContext.isNotEmpty) {
      for (final item in webContext.take(2)) {
        buf.writeln('• [${item.sourceName}] ${item.title}：${item.snippet}');
      }
    } else {
      if (question.type == QuestionType.trueFalse) {
        buf.writeln('• 判断题避坑：留意题干中“只要…就…”、“完全不需要”、“所有”等绝对化表述，核查是否存在前置条件。');
      } else if (question.type == QuestionType.multipleChoice) {
        buf.writeln('• 多选题避坑：逐项核对各选项是否符合题干限定场景，排查方向相反或张冠李戴的干扰项。');
      } else {
        buf.writeln('• 延伸提示：作答主观题时切忌只写口号词，每个要点后务必补上一句具体原因或工程实例。');
      }
    }

    return buf.toString().trim();
  }

  /// 将联网检索资料或抓取的网页正文一键转化为结构化题库卡片列表。
  /// - `useAi == true`：调用 `settings` 中配置的 OpenAI 兼容大模型出题制卡；
  /// - `useAi == false`：免 Key 本地规则智能切分标题层级、定义句与要点段落生成背题/自测卡片；
  /// - `targetTypes`：可选目标题型集合（为空时自动均衡产出多题型；非空时严格按所选题型均衡生成）。
  Future<List<Question>> convertMaterialsToQuestions({
    required String topicTitle,
    required String combinedContent,
    required String sourceUrl,
    required AppSettings settings,
    required bool useAi,
    int targetCount = 8,
    Set<QuestionType>? targetTypes,
  }) async {
    final cleanContent = combinedContent.trim();
    if (cleanContent.isEmpty) {
      throw const FormatException('待转换的资料内容为空，请先检索勾选资料或抓取网页正文。');
    }

    final safeCount = targetCount.clamp(1, 25);
    final chapterName =
        topicTitle.trim().isEmpty ? '网络资料精编' : topicTitle.trim();
    final effectiveTargetTypes =
        (targetTypes != null && targetTypes.isNotEmpty)
            ? Set<QuestionType>.from(targetTypes)
            : null;

    if (useAi) {
      if (!settings.hasAiKey) {
        throw StateError(
          '尚未配置 AI API Key。请前往「设置」填写 API Key，或直接使用「⚡ 免 Key 本地规则一键转题卡」。',
        );
      }

      final truncatedMaterial = cleanContent.length > 7500
          ? '${cleanContent.substring(0, 7500)}\n...(后略)'
          : cleanContent;

      final allowedTypes = effectiveTargetTypes != null
          ? _orderedQuestionTypes(effectiveTargetTypes)
          : const <QuestionType>[
              QuestionType.singleChoice,
              QuestionType.multipleChoice,
              QuestionType.trueFalse,
              QuestionType.fillBlank,
              QuestionType.essay,
              QuestionType.thinking,
              QuestionType.shortAnswer,
              QuestionType.termDefinition,
            ];

      final allowedTypeNames = allowedTypes.map((t) => t.name).join(' | ');
      final allowedTypeDesc =
          allowedTypes.map((t) => '${t.label}(${t.name})').join('、');

      final typeConstraintLine = effectiveTargetTypes != null
          ? '【题型强约束】只允许输出以下用户勾选的题型：$allowedTypeDesc，严禁输出列表之外的其他题型，且各类题型数量尽量均衡分布。'
          : '【题型分布】请均衡覆盖多种题型（可包含：$allowedTypeDesc）。';

      final systemPrompt =
          '你是专业考试命题专家。请根据用户提供的学习资料，提炼生成 $safeCount 道高质量复习题卡。\n'
          '$typeConstraintLine\n'
          '必须严格只输出合法的 JSON 数组（不要加任何多余解释文字），数组中每个元素结构如下：\n'
          '[\n'
          '  {\n'
          '    "type": "$allowedTypeNames",\n'
          '    "stem": "题干内容（填空题必须用 ________ 标记每个空格）",\n'
          '    "options": [{"label": "A", "text": "选项A"}, {"label": "B", "text": "选项B"}],\n'
          '    "correctOptionLabels": ["A"],\n'
          '    "blankAnswers": ["第1空标准答案", "第2空标准答案"],\n'
          '    "answerPoints": [{"title": "步骤 1：要点标题", "detail": "具体阐述内容"}],\n'
          '    "answerText": "完整参考答案文本",\n'
          '    "explanation": "解析、判断依据或助记口诀"\n'
          '  }\n'
          ']\n'
          '各题型格式要求：\n'
          '1. singleChoice（单选题）：提供 A/B/C/D 四个 options，correctOptionLabels 为单元素数组如 ["A"]，blankAnswers 留空数组。\n'
          '2. multipleChoice（多选题）：提供 A/B/C/D 四个 options，correctOptionLabels 为 2~4 个正确标签，blankAnswers 留空数组。\n'
          '3. trueFalse（判断题）：options 固定为 [{"label": "A", "text": "正确"}, {"label": "B", "text": "错误"}]，correctOptionLabels 为 ["A"] 或 ["B"]，explanation 须写明正误依据。\n'
          '4. fillBlank（填空题）：stem 中必须使用 ________（8个下划线）标出 1~3 个核心空格，blankAnswers 数组严格按空格顺序填入标准答案（同义答案可用 | 分隔），options 留空数组。\n'
          '5. essay（解答题）：必须提供 2~4 个分步 answerPoints（title 使用“步骤 1：...”、“步骤 2：...”格式），detail 给出清晰推导/阐述过程，options 留空数组。\n'
          '6. thinking / shortAnswer / termDefinition：提供 2~4 个结构化 answerPoints，options 与 blankAnswers 留空数组。';

      final userPrompt =
          '专题名称：$chapterName\n'
          '参考来源：$sourceUrl\n'
          '目标题量：$safeCount 题\n'
          '限定题型：$allowedTypeDesc\n\n'
          '资料正文：\n$truncatedMaterial';

      final rawReply = await _callOpenAiChatCompletion(
        settings: settings,
        systemPrompt: systemPrompt,
        userPrompt: userPrompt,
        timeout: const Duration(seconds: 40),
      );

      final parsedAiQuestions = parseAiQuestionsJson(
        rawReply,
        chapterName: chapterName,
        sourceUrl: sourceUrl,
        targetTypes: effectiveTargetTypes,
      );

      if (parsedAiQuestions.isNotEmpty) {
        return parsedAiQuestions;
      }
      // 若大模型返回格式异常或全部不符合题型约束，自动兜底采用本地规则保证出题成功
    }

    return buildRuleBasedQuestions(
      topicTitle: chapterName,
      combinedContent: cleanContent,
      sourceUrl: sourceUrl,
      targetCount: safeCount,
      targetTypes: effectiveTargetTypes,
    );
  }

  /// 免 Key 本地规则建库引擎：
  /// 按正文标题层级、定义句、列表与要点段落智能切分为结构化 `Question` 卡片（附带 `sourceUrl` 溯源）。
  /// 当 [targetTypes] 非空时，严格只输出用户所选题型并保持各类题型数量均衡。
  static List<Question> buildRuleBasedQuestions({
    required String topicTitle,
    required String combinedContent,
    required String sourceUrl,
    int targetCount = 8,
    Set<QuestionType>? targetTypes,
  }) {
    final normalized = _normalizeMultilineText(combinedContent);
    if (normalized.isEmpty) return const [];

    final safeTarget = targetCount.clamp(1, 25);
    final chapter = topicTitle.trim().isEmpty ? '网络资料导入' : topicTitle.trim();
    final cleanUrl = sourceUrl.trim();
    final nowMicros = DateTime.now().microsecondsSinceEpoch;

    // 第一步：将资料切分为带小标题的知识块（Section）
    final sections = _splitIntoKnowledgeSections(normalized, defaultTitle: chapter);

    // 若整篇只有 1~2 个长段落但目标题数较多，进一步按核心自然段拆细
    final expandedSections = <_MaterialSection>[];
    for (final sec in sections) {
      if (sections.length < safeTarget && sec.bodyParagraphs.length >= 3) {
        final hasBullets = sec.bodyParagraphs.any(_isBulletOrNumberedLine);
        if (hasBullets) {
          expandedSections.add(sec);
        } else {
          for (var i = 0; i < sec.bodyParagraphs.length; i += 2) {
            final slice = sec.bodyParagraphs.skip(i).take(2).toList();
            final subTitle = i == 0
                ? sec.heading
                : _extractKeyPhraseFromSentence(slice.first, fallback: sec.heading);
            expandedSections.add(
              _MaterialSection(
                heading: subTitle,
                bodyParagraphs: slice,
                sectionSourceUrl: sec.sectionSourceUrl.isNotEmpty
                    ? sec.sectionSourceUrl
                    : cleanUrl,
              ),
            );
          }
        }
      } else {
        expandedSections.add(sec);
      }
    }

    // 提炼结构化事实与概念池，供填空题、判断题、选择题、解答题共用
    final facts = _extractMaterialFacts(
      expandedSections,
      defaultChapter: chapter,
      fallbackUrl: cleanUrl,
    );

    // 路径 A：用户显式指定了目标题型集合 -> 严格按所选题型均衡生成
    if (targetTypes != null && targetTypes.isNotEmpty) {
      return _buildTargetedRuleQuestions(
        sections: expandedSections,
        facts: facts,
        normalizedText: normalized,
        chapter: chapter,
        sourceUrl: cleanUrl,
        targetCount: safeTarget,
        targetTypes: targetTypes,
        nowMicros: nowMicros,
      );
    }

    // 路径 B：未指定 targetTypes -> 保留既有高质量自然切分，并按剩余额度均衡补充多题型
    final questions = <Question>[];
    final usedStems = <String>{};
    final conceptPairsForQuiz = <({String term, String summary, String url})>[];

    for (final sec in expandedSections) {
      if (questions.length >= safeTarget) break;

      final cardUrl =
          sec.sectionSourceUrl.isNotEmpty ? sec.sectionSourceUrl : cleanUrl;
      final built = _buildSubjectiveCardFromSection(
        sec,
        index: questions.length,
        idPrefix: 'web_rule_${nowMicros}_${questions.length}',
        chapter: chapter,
        sourceUrl: cardUrl,
      );

      if (built != null) {
        questions.add(built);
        usedStems.add(_normalizeStemKey(built.stem));
        final firstDetail = built.effectiveAnswerPoints.isNotEmpty
            ? built.effectiveAnswerPoints.first.detail
            : built.answerText;
        final conciseTerm = _cleanHeadingLabel(sec.heading);
        if (conciseTerm.length >= 2 &&
            conciseTerm.length <= 24 &&
            firstDetail.trim().length >= 10) {
          conceptPairsForQuiz.add((
            term: conciseTerm,
            summary: _summarizeSnippet(firstDetail, maxChars: 68),
            url: cardUrl,
          ));
        }
      }
    }

    // 若还有题量余量，均衡补充填空题、判断题、解答题、单选题
    if (questions.length < safeTarget) {
      final supplementalPool = <QuestionType>[
        QuestionType.fillBlank,
        QuestionType.trueFalse,
        QuestionType.essay,
        QuestionType.singleChoice,
      ];
      final cursors = <QuestionType, int>{};
      var noProgressRounds = 0;
      var typeCursor = 0;

      while (questions.length < safeTarget &&
          noProgressRounds < supplementalPool.length) {
        final qType = supplementalPool[typeCursor % supplementalPool.length];
        typeCursor++;
        final attemptIdx = cursors[qType] ?? 0;
        cursors[qType] = attemptIdx + 1;

        Question? candidate;
        if (qType == QuestionType.singleChoice &&
            conceptPairsForQuiz.length >= 4 &&
            attemptIdx == 0) {
          candidate = _buildSelfTestChoiceQuestion(
            concepts: conceptPairsForQuiz,
            index: questions.length,
            id: 'web_rule_${nowMicros}_choice_${questions.length}',
            chapter: chapter,
            sourceUrl: cleanUrl,
          );
        } else {
          candidate = _buildTypedRuleQuestion(
            type: qType,
            attemptIndex: attemptIdx,
            sections: expandedSections,
            facts: facts,
            normalizedText: normalized,
            orderIndex: questions.length,
            id: 'web_rule_${nowMicros}_${qType.name}_${questions.length}',
            chapter: chapter,
            sourceUrl: cleanUrl,
            usedStems: usedStems,
          );
        }

        if (candidate != null &&
            usedStems.add(_normalizeStemKey(candidate.stem))) {
          questions.add(candidate.copyWith(orderIndex: questions.length));
          noProgressRounds = 0;
        } else {
          noProgressRounds++;
        }
      }
    }

    // 兜底：若极端短文本未命中分段规则，直接构建一张核心识记卡
    if (questions.isEmpty) {
      final sentences = _splitSentences(normalized);
      final points = <AnswerPoint>[];
      for (var i = 0; i < sentences.length && i < 4; i++) {
        points.add(
          AnswerPoint(
            title: _extractPointTitle(sentences[i], index: i + 1),
            detail: sentences[i],
          ),
        );
      }
      final effectivePoints = points.isNotEmpty
          ? points
          : [AnswerPoint(title: '核心要点', detail: normalized)];

      questions.add(
        Question(
          id: 'web_rule_${nowMicros}_0',
          deckId: '',
          chapter: chapter,
          orderIndex: 0,
          type: QuestionType.shortAnswer,
          stem: '简述关于「$chapter」的核心内容与记忆要点。',
          answerPoints: effectivePoints,
          answerText: effectivePoints
              .map((p) => '${p.title}\n${p.detail}')
              .join('\n\n'),
          explanation: cleanUrl.isNotEmpty ? '资料溯源：$cleanUrl' : '由网络资料智能提炼生成',
          sourceUrl: cleanUrl,
        ),
      );
    }

    return [
      for (var i = 0; i < questions.length && i < safeTarget; i++)
        questions[i].copyWith(orderIndex: i),
    ];
  }

  static List<QuestionType> _orderedQuestionTypes(Set<QuestionType> types) {
    const canonicalOrder = [
      QuestionType.singleChoice,
      QuestionType.multipleChoice,
      QuestionType.trueFalse,
      QuestionType.fillBlank,
      QuestionType.essay,
      QuestionType.thinking,
      QuestionType.shortAnswer,
      QuestionType.termDefinition,
    ];
    return canonicalOrder.where(types.contains).toList(growable: false);
  }

  static List<Question> _buildTargetedRuleQuestions({
    required List<_MaterialSection> sections,
    required List<_MaterialFact> facts,
    required String normalizedText,
    required String chapter,
    required String sourceUrl,
    required int targetCount,
    required Set<QuestionType> targetTypes,
    required int nowMicros,
  }) {
    final orderedTypes = _orderedQuestionTypes(targetTypes);
    if (orderedTypes.isEmpty) return const [];

    final questions = <Question>[];
    final usedStems = <String>{};
    final cursors = <QuestionType, int>{};

    var roundIndex = 0;
    var consecutiveMisses = 0;
    final maxAttempts = targetCount * orderedTypes.length * 3 + 12;

    while (questions.length < targetCount &&
        roundIndex < maxAttempts &&
        consecutiveMisses < orderedTypes.length * 2) {
      final qType = orderedTypes[roundIndex % orderedTypes.length];
      roundIndex++;

      final attempt = cursors[qType] ?? 0;
      cursors[qType] = attempt + 1;

      final built = _buildTypedRuleQuestion(
        type: qType,
        attemptIndex: attempt,
        sections: sections,
        facts: facts,
        normalizedText: normalizedText,
        orderIndex: questions.length,
        id: 'web_rule_${nowMicros}_${qType.name}_${questions.length}',
        chapter: chapter,
        sourceUrl: sourceUrl,
        usedStems: usedStems,
      );

      if (built != null && usedStems.add(_normalizeStemKey(built.stem))) {
        questions.add(built.copyWith(orderIndex: questions.length));
        consecutiveMisses = 0;
      } else {
        consecutiveMisses++;
      }
    }

    // 兜底保障：确保用户选中的每种题型在额度允许范围内尽量至少产出 1 题
    if (questions.isEmpty) {
      final fallbackType = orderedTypes.first;
      final fallback = _buildFallbackTypedQuestion(
        type: fallbackType,
        normalizedText: normalizedText,
        chapter: chapter,
        sourceUrl: sourceUrl,
        id: 'web_rule_${nowMicros}_${fallbackType.name}_0',
        orderIndex: 0,
      );
      questions.add(fallback);
    }

    return [
      for (var i = 0; i < questions.length && i < targetCount; i++)
        questions[i].copyWith(orderIndex: i),
    ];
  }

  static List<_MaterialFact> _extractMaterialFacts(
    List<_MaterialSection> sections, {
    required String defaultChapter,
    required String fallbackUrl,
  }) {
    final facts = <_MaterialFact>[];
    final seenDetails = <String>{};

    void addFact(_MaterialFact fact) {
      final key = _normalizeStemKey('${fact.term}|${fact.detail}');
      if (fact.detail.trim().length < 6 || !seenDetails.add(key)) return;
      facts.add(fact);
    }

    final defRegex = RegExp(
      r'^([^\n，。；：:]{2,22}?(?:[（\(][A-Za-z0-9\-/\s]{2,16}[）\)])?)\s*(是指|指的是|定义为|又称|简称|是一种|是一类|系指)(.+)$',
      dotAll: true,
    );

    for (final sec in sections) {
      final secHeading = _cleanHeadingLabel(sec.heading);
      final secUrl =
          sec.sectionSourceUrl.isNotEmpty ? sec.sectionSourceUrl : fallbackUrl;

      for (final para in sec.bodyParagraphs) {
        final lines = para
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();

        for (final line in lines) {
          if (_isBulletOrNumberedLine(line) || _hasColonKeyPoint(line)) {
            final pt = _parseLineToAnswerPoint(line, index: facts.length + 1);
            if (pt.title.length >= 2 &&
                pt.title.length <= 24 &&
                pt.detail.length >= 6) {
              addFact(
                _MaterialFact(
                  term: pt.title,
                  detail: pt.detail,
                  fullSentence: '${pt.title}：${pt.detail}',
                  sectionHeading:
                      secHeading.isNotEmpty ? secHeading : defaultChapter,
                  sourceUrl: secUrl,
                  isDefinition: false,
                  isBullet: true,
                ),
              );
              continue;
            }
          }

          for (final sent in _splitSentences(line)) {
            final defMatch = defRegex.firstMatch(sent);
            if (defMatch != null) {
              final term = _cleanHeadingLabel(defMatch.group(1)!);
              final connector = defMatch.group(2)!;
              final rest = defMatch.group(3)!.trim();
              if (term.length >= 2 && term.length <= 26 && rest.length >= 6) {
                addFact(
                  _MaterialFact(
                    term: term,
                    detail: '$connector$rest',
                    fullSentence: sent,
                    sectionHeading:
                        secHeading.isNotEmpty ? secHeading : defaultChapter,
                    sourceUrl: secUrl,
                    isDefinition: true,
                    isBullet: false,
                  ),
                );
                continue;
              }
            }

            if (sent.length >= 12) {
              final keyTerm = _extractCandidateBlankTerm(
                sent,
                fallbackHeading: secHeading,
              );
              addFact(
                _MaterialFact(
                  term: keyTerm,
                  detail: sent,
                  fullSentence: sent,
                  sectionHeading:
                      secHeading.isNotEmpty ? secHeading : defaultChapter,
                  sourceUrl: secUrl,
                  isDefinition: false,
                  isBullet: false,
                ),
              );
            }
          }
        }
      }
    }

    return facts;
  }

  static Question? _buildTypedRuleQuestion({
    required QuestionType type,
    required int attemptIndex,
    required List<_MaterialSection> sections,
    required List<_MaterialFact> facts,
    required String normalizedText,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    switch (type) {
      case QuestionType.fillBlank:
        return _buildFillBlankCard(
          facts: facts,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
      case QuestionType.trueFalse:
        return _buildTrueFalseCard(
          facts: facts,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
      case QuestionType.essay:
        return _buildEssayCard(
          sections: sections,
          facts: facts,
          normalizedText: normalizedText,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
      case QuestionType.singleChoice:
        return _buildSingleChoiceFromFacts(
          facts: facts,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
      case QuestionType.multipleChoice:
        return _buildMultipleChoiceFromFacts(
          facts: facts,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
      case QuestionType.thinking:
      case QuestionType.shortAnswer:
      case QuestionType.termDefinition:
        return _buildSubjectiveCardWithExplicitType(
          targetType: type,
          sections: sections,
          facts: facts,
          attemptIndex: attemptIndex,
          orderIndex: orderIndex,
          id: id,
          chapter: chapter,
          sourceUrl: sourceUrl,
          usedStems: usedStems,
        );
    }
  }

  static Question? _buildFillBlankCard({
    required List<_MaterialFact> facts,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    if (facts.isEmpty) return null;

    // 优先定义句与要点项，其次普通关键句
    final prioritized = [
      ...facts.where((f) => f.isDefinition),
      ...facts.where((f) => f.isBullet && !f.isDefinition),
      ...facts.where((f) => !f.isDefinition && !f.isBullet),
    ];

    for (var offset = attemptIndex; offset < prioritized.length; offset++) {
      final fact = prioritized[offset];
      final cardUrl =
          fact.sourceUrl.isNotEmpty ? fact.sourceUrl : sourceUrl;
      final cleanTerm = fact.term.trim();
      if (cleanTerm.length < 2 || cleanTerm.length > 26) continue;

      String stem;
      final blanks = <String>[];

      if (fact.isDefinition) {
        final replaced = fact.fullSentence.replaceFirst(cleanTerm, '________');
        if (replaced == fact.fullSentence) continue;
        stem = replaced;
        blanks.add(cleanTerm);
      } else if (fact.isBullet) {
        final ctxPrefix = fact.sectionHeading.isNotEmpty
            ? '在「${fact.sectionHeading}」中，'
            : '';
        final cleanDetail = fact.detail.replaceFirst(RegExp(r'^[：:\s]+'), '');
        stem = '${ctxPrefix}________的核心要点是：$cleanDetail';
        blanks.add(cleanTerm);
      } else {
        final idx = fact.fullSentence.indexOf(cleanTerm);
        if (idx >= 0) {
          stem = fact.fullSentence.replaceFirst(cleanTerm, '________');
          blanks.add(cleanTerm);
        } else {
          continue;
        }
      }

      if (!stem.contains('________') || blanks.isEmpty) continue;
      if (usedStems.contains(_normalizeStemKey(stem))) continue;

      final answerSummary = blanks.length == 1
          ? blanks.first
          : [
              for (var i = 0; i < blanks.length; i++)
                '第 ${i + 1} 空：${blanks[i]}',
            ].join('\n');

      final blankPoints = [
        for (var i = 0; i < blanks.length; i++)
          AnswerPoint(title: '第 ${i + 1} 空', detail: blanks[i]),
      ];

      final explanationParts = <String>[
        '原句依据：${fact.fullSentence}',
        if (cardUrl.isNotEmpty) '资料来源：$cardUrl',
      ];

      return Question(
        id: id,
        deckId: '',
        chapter: chapter,
        orderIndex: orderIndex,
        type: QuestionType.fillBlank,
        stem: stem,
        blankAnswers: blanks,
        answerPoints: blankPoints,
        answerText: answerSummary,
        explanation: explanationParts.join(' ｜ '),
        sourceUrl: cardUrl,
      );
    }

    return null;
  }

  static Question? _buildTrueFalseCard({
    required List<_MaterialFact> facts,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    if (facts.isEmpty) return null;

    // 偶数次优先生成“正确”题，奇数次优先生成“错误”题，保证正误均衡
    final preferFalse = attemptIndex.isOdd;

    for (var offset = 0; offset < facts.length; offset++) {
      final fact = facts[(attemptIndex + offset) % facts.length];
      final cardUrl =
          fact.sourceUrl.isNotEmpty ? fact.sourceUrl : sourceUrl;

      String statement;
      bool isTrueStatement;
      String reason;

      if (preferFalse) {
        final mutated = _createFalseStatementFromFact(fact, allFacts: facts);
        if (mutated != null) {
          statement = mutated.statement;
          isTrueStatement = false;
          reason = mutated.reason;
        } else {
          statement = _formatTrueStatement(fact);
          isTrueStatement = true;
          reason = '该表述与原文知识点一致：${fact.fullSentence}';
        }
      } else {
        statement = _formatTrueStatement(fact);
        isTrueStatement = true;
        reason = '该表述与原文知识点一致：${fact.fullSentence}';
      }

      final stem = '判断正误：$statement';
      if (usedStems.contains(_normalizeStemKey(stem))) continue;

      final correctLabel = isTrueStatement ? 'A' : 'B';
      final explanationParts = <String>[
        reason,
        if (cardUrl.isNotEmpty) '资料来源：$cardUrl',
      ];

      return Question(
        id: id,
        deckId: '',
        chapter: chapter,
        orderIndex: orderIndex,
        type: QuestionType.trueFalse,
        stem: stem,
        options: const [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ],
        correctOptionLabels: [correctLabel],
        answerText: isTrueStatement ? '正确答案：正确' : '正确答案：错误',
        explanation: explanationParts.join(' ｜ '),
        sourceUrl: cardUrl,
      );
    }

    return null;
  }

  static String _formatTrueStatement(_MaterialFact fact) {
    if (fact.isBullet) {
      final prefix = fact.sectionHeading.isNotEmpty
          ? '在「${fact.sectionHeading}」中，'
          : '';
      return '$prefix「${fact.term}」的核心内容为：${fact.detail}';
    }
    return fact.fullSentence;
  }

  static ({String statement, String reason})? _createFalseStatementFromFact(
    _MaterialFact fact, {
    required List<_MaterialFact> allFacts,
  }) {
    // 策略 1：同类概念张冠李戴（高质量考试干扰项）
    if (fact.term.length >= 2) {
      for (final other in allFacts) {
        if (other.term != fact.term &&
            other.term.length >= 2 &&
            other.detail != fact.detail &&
            other.detail.length >= 8) {
          if (fact.isBullet && other.isBullet) {
            final prefix = fact.sectionHeading.isNotEmpty
                ? '在「${fact.sectionHeading}」中，'
                : '';
            return (
              statement: '$prefix「${fact.term}」的核心内容为：${other.detail}',
              reason:
                  '该说法错误。所述内容实际对应「${other.term}」；而「${fact.term}」的正确表述为：${fact.detail}',
            );
          }
          if (fact.isDefinition) {
            final swapped = fact.fullSentence.replaceFirst(fact.term, other.term);
            if (swapped != fact.fullSentence) {
              return (
                statement: swapped,
                reason:
                    '该说法错误。该定义对应的概念应为「${fact.term}」，而非「${other.term}」。',
              );
            }
          }
        }
      }
    }

    // 策略 2：精准谓词反义改写（如 必须->无需、升高->降低）
    const flipPairs = <(String, String)>[
      ('必须', '无需'),
      ('需要', '不需要'),
      ('升高', '降低'),
      ('提高', '降低'),
      ('增加', '减少'),
      ('增大', '减小'),
      ('最高', '最低'),
      ('最严重', '最轻微'),
      ('无相对位移', '必须依靠剧烈对流'),
      ('无需介质', '必须依赖固体介质'),
      ('不能', '完全可以'),
      ('不得', '可以随意'),
      ('包括', '不包括'),
      ('属于', '不属于'),
      ('能够', '无法'),
      ('显著减少', '大幅增加'),
      ('减少', '显著增加'),
    ];

    final base = _formatTrueStatement(fact);
    for (final (from, to) in flipPairs) {
      if (base.contains(from)) {
        final flipped = base.replaceFirst(from, to);
        return (
          statement: flipped,
          reason: '该说法错误。原文明确为“$from”而非“$to”，正确依据：${fact.fullSentence}',
        );
      }
    }

    return null;
  }

  static Question? _buildEssayCard({
    required List<_MaterialSection> sections,
    required List<_MaterialFact> facts,
    required String normalizedText,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    // 优先选择包含多要点/多段落的章节转化为分步解答题
    final sortedSections = [...sections]..sort((a, b) {
        final aScore = a.bodyParagraphs.length;
        final bScore = b.bodyParagraphs.length;
        return bScore.compareTo(aScore);
      });

    for (var offset = 0; offset < sortedSections.length; offset++) {
      final sec = sortedSections[(attemptIndex + offset) % sortedSections.length];
      final heading = _cleanHeadingLabel(sec.heading);
      final topic = heading.isNotEmpty ? heading : chapter;
      final cardUrl =
          sec.sectionSourceUrl.isNotEmpty ? sec.sectionSourceUrl : sourceUrl;

      final stepPoints = _extractEssayStepsFromSection(sec);
      if (stepPoints.isEmpty) continue;

      final stemTemplates = [
        '【综合解答】结合「$topic」的相关知识，请分步骤系统阐述其核心原理与关键要点。',
        '【分析解答】围绕「$topic」，按逻辑步骤拆解其关键机制、重点内容及实践应用。',
        '【论述解答】请系统梳理「$topic」的知识框架，并分步骤说明各核心环节。',
      ];
      final stem = stemTemplates[(attemptIndex + offset) % stemTemplates.length];
      if (usedStems.contains(_normalizeStemKey(stem))) continue;

      final answerText =
          stepPoints.map((p) => '${p.title}\n${p.detail}').join('\n\n');
      final explanationParts = <String>[
        '解题思路：共分 ${stepPoints.length} 步作答（${stepPoints.map((p) => p.title).join(' → ')}）',
        if (cardUrl.isNotEmpty) '资料来源：$cardUrl',
      ];

      return Question(
        id: id,
        deckId: '',
        chapter: chapter,
        orderIndex: orderIndex,
        type: QuestionType.essay,
        stem: stem,
        answerPoints: stepPoints,
        answerText: answerText,
        explanation: explanationParts.join(' ｜ '),
        sourceUrl: cardUrl,
      );
    }

    // 若章节均已使用，基于全局知识点聚合生成综合分步解答题
    if (facts.length >= 2) {
      final stepPoints = <AnswerPoint>[];
      final start = (attemptIndex * 2) % facts.length;
      for (var i = 0; i < 3 && i < facts.length; i++) {
        final f = facts[(start + i) % facts.length];
        stepPoints.add(
          AnswerPoint(
            title: '步骤 ${i + 1}：${f.term}',
            detail: f.detail,
          ),
        );
      }
      final stem = '【专题综合解答 ${attemptIndex + 1}】请结合「$chapter」的核心资料，分步骤系统分析相关知识点。';
      if (!usedStems.contains(_normalizeStemKey(stem))) {
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.essay,
          stem: stem,
          answerPoints: stepPoints,
          answerText:
              stepPoints.map((p) => '${p.title}\n${p.detail}').join('\n\n'),
          explanation: sourceUrl.isNotEmpty
              ? '解题思路：按步骤逐点展开 ｜ 资料来源：$sourceUrl'
              : '解题思路：按步骤逐点展开并结合核心概念作答',
          sourceUrl: sourceUrl,
        );
      }
    }

    return null;
  }

  static List<AnswerPoint> _extractEssayStepsFromSection(_MaterialSection sec) {
    final fullBody = sec.bodyParagraphs.join('\n').trim();
    if (fullBody.isEmpty) return const [];

    final rawPoints = <AnswerPoint>[];
    final bulletLines = <String>[];
    for (final p in sec.bodyParagraphs) {
      for (final l in p.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty)) {
        if (_isBulletOrNumberedLine(l) || _hasColonKeyPoint(l)) {
          bulletLines.add(l);
        }
      }
    }

    if (bulletLines.length >= 2) {
      for (var i = 0; i < bulletLines.length && i < 5; i++) {
        final pt = _parseLineToAnswerPoint(bulletLines[i], index: i + 1);
        rawPoints.add(
          AnswerPoint(
            title: '步骤 ${i + 1}：${pt.title}',
            detail: pt.detail,
          ),
        );
      }
    } else {
      final sentences = _splitSentences(fullBody);
      for (var i = 0; i < sentences.length && i < 4; i++) {
        final subTitle = _extractPointTitle(sentences[i], index: i + 1);
        rawPoints.add(
          AnswerPoint(
            title: '步骤 ${i + 1}：$subTitle',
            detail: sentences[i],
          ),
        );
      }
    }

    if (rawPoints.length == 1) {
      // 单句资料也补充第二步总结，确保解答题具备分步结构
      rawPoints.add(
        AnswerPoint(
          title: '步骤 2：要点归纳与应用',
          detail: '围绕「${_cleanHeadingLabel(sec.heading)}」紧扣上述核心机理与边界条件，在答题时结合具体场景给出明确结论。',
        ),
      );
    }

    return rawPoints;
  }

  static Question? _buildSingleChoiceFromFacts({
    required List<_MaterialFact> facts,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    final namedFacts = facts
        .where((f) => f.term.length >= 2 && f.term.length <= 24 && f.detail.length >= 8)
        .toList();
    if (namedFacts.isEmpty) return null;

    const fallbackDistractors = [
      '仅适用于理想静态条件下且无需考虑能量或物质传递的假设过程',
      '与该核心概念机理完全相反、在实际应用中通常应避免的做法',
      '仅涉及常规表面现象而不影响核心性能与安全边界的次要因素',
    ];

    for (var offset = 0; offset < namedFacts.length; offset++) {
      final targetIdx = (attemptIndex + offset) % namedFacts.length;
      final target = namedFacts[targetIdx];
      final stem = '根据所学资料，下列哪项准确描述了「${target.term}」的核心内容？';
      if (usedStems.contains(_normalizeStemKey(stem))) continue;

      final distractors = <String>[];
      final distractorTerms = <String>[];
      for (var i = 0; i < namedFacts.length && distractors.length < 3; i++) {
        if (i == targetIdx) continue;
        final candidate = namedFacts[i];
        final summary = _summarizeSnippet(candidate.detail, maxChars: 68);
        if (summary != _summarizeSnippet(target.detail, maxChars: 68) &&
            !distractors.contains(summary)) {
          distractors.add(summary);
          distractorTerms.add(candidate.term);
        }
      }

      var fbIdx = 0;
      while (distractors.length < 3 && fbIdx < fallbackDistractors.length) {
        distractors.add(fallbackDistractors[fbIdx++]);
      }

      final labels = ['A', 'B', 'C', 'D'];
      final correctSlot = (orderIndex + attemptIndex) % 4;
      final options = <QuestionOption>[];
      var dIdx = 0;
      final targetSummary = _summarizeSnippet(target.detail, maxChars: 68);

      for (var slot = 0; slot < 4; slot++) {
        if (slot == correctSlot) {
          options.add(QuestionOption(label: labels[slot], text: targetSummary));
        } else {
          options.add(
            QuestionOption(label: labels[slot], text: distractors[dIdx++]),
          );
        }
      }

      final correctLabel = labels[correctSlot];
      final cardUrl =
          target.sourceUrl.isNotEmpty ? target.sourceUrl : sourceUrl;
      final explanationParts = <String>[
        if (distractorTerms.isNotEmpty)
          '其余干扰项分别对应：${distractorTerms.map((t) => '「$t」').join('、')}',
        if (cardUrl.isNotEmpty) '资料来源：$cardUrl',
      ];

      return Question(
        id: id,
        deckId: '',
        chapter: chapter,
        orderIndex: orderIndex,
        type: QuestionType.singleChoice,
        stem: stem,
        options: options,
        correctOptionLabels: [correctLabel],
        answerText: '正确答案：$correctLabel',
        explanation: explanationParts.join(' ｜ '),
        sourceUrl: cardUrl,
      );
    }

    return null;
  }

  static Question? _buildMultipleChoiceFromFacts({
    required List<_MaterialFact> facts,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    if (facts.length < 2) return null;

    final first = facts[attemptIndex % facts.length];
    final second = facts[(attemptIndex + 1) % facts.length];
    final topic = first.sectionHeading.isNotEmpty ? first.sectionHeading : chapter;
    final stem = '关于「$topic」，下列哪些表述是正确的？（多选）';
    if (usedStems.contains(_normalizeStemKey(stem))) return null;

    final trueOpt1 = _summarizeSnippet(_formatTrueStatement(first), maxChars: 68);
    final trueOpt2 = _summarizeSnippet(_formatTrueStatement(second), maxChars: 68);
    final false1 = _createFalseStatementFromFact(first, allFacts: facts)?.statement ??
        '该知识点在任何条件下均无需遵循基本机理与规范要求。';
    final false2 = _createFalseStatementFromFact(second, allFacts: facts)?.statement ??
        '上述核心要素彼此完全孤立，实际分析时可全部忽略。';

    final options = [
      QuestionOption(label: 'A', text: trueOpt1),
      QuestionOption(label: 'B', text: _summarizeSnippet(false1, maxChars: 68)),
      QuestionOption(label: 'C', text: trueOpt2),
      QuestionOption(label: 'D', text: _summarizeSnippet(false2, maxChars: 68)),
    ];
    final cardUrl = first.sourceUrl.isNotEmpty ? first.sourceUrl : sourceUrl;

    return Question(
      id: id,
      deckId: '',
      chapter: chapter,
      orderIndex: orderIndex,
      type: QuestionType.multipleChoice,
      stem: stem,
      options: options,
      correctOptionLabels: const ['A', 'C'],
      answerText: '正确答案：A、C',
      explanation: cardUrl.isNotEmpty
          ? 'A、C 与原文表述一致，B、D 存在概念或条件偏差 ｜ 资料来源：$cardUrl'
          : 'A、C 与原文表述一致，B、D 存在概念或条件偏差',
      sourceUrl: cardUrl,
    );
  }

  static Question? _buildSubjectiveCardWithExplicitType({
    required QuestionType targetType,
    required List<_MaterialSection> sections,
    required List<_MaterialFact> facts,
    required int attemptIndex,
    required int orderIndex,
    required String id,
    required String chapter,
    required String sourceUrl,
    required Set<String> usedStems,
  }) {
    for (var offset = 0; offset < sections.length; offset++) {
      final sec = sections[(attemptIndex + offset) % sections.length];
      final cardUrl =
          sec.sectionSourceUrl.isNotEmpty ? sec.sectionSourceUrl : sourceUrl;
      final base = _buildSubjectiveCardFromSection(
        sec,
        index: orderIndex,
        idPrefix: id,
        chapter: chapter,
        sourceUrl: cardUrl,
      );
      if (base == null) continue;

      final heading = _cleanHeadingLabel(sec.heading);
      String stem;
      if (targetType == QuestionType.termDefinition) {
        stem = heading.isNotEmpty ? heading : base.stem;
      } else if (targetType == QuestionType.thinking) {
        stem = heading.endsWith('？') || heading.endsWith('?')
            ? heading
            : '请结合所学资料思考分析：「${heading.isNotEmpty ? heading : chapter}」包含哪些核心要点与内在关联？';
      } else {
        stem = _composeNaturalQuestionStem(heading, chapter: chapter);
      }

      if (usedStems.contains(_normalizeStemKey(stem))) continue;

      return base.copyWith(
        id: id,
        orderIndex: orderIndex,
        type: targetType,
        stem: stem,
      );
    }

    // 若章节已遍历完，对名词解释可从定义型/要点型事实补充
    if (targetType == QuestionType.termDefinition && facts.isNotEmpty) {
      for (var offset = 0; offset < facts.length; offset++) {
        final f = facts[(attemptIndex + offset) % facts.length];
        if (f.term.length < 2 || usedStems.contains(_normalizeStemKey(f.term))) {
          continue;
        }
        final cardUrl = f.sourceUrl.isNotEmpty ? f.sourceUrl : sourceUrl;
        final pts = [AnswerPoint(title: '核心释义', detail: f.fullSentence)];
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.termDefinition,
          stem: f.term,
          answerPoints: pts,
          answerText: '核心释义\n${f.fullSentence}',
          explanation: cardUrl.isNotEmpty ? '资料来源：$cardUrl' : '由网络资料提炼',
          sourceUrl: cardUrl,
        );
      }
    }

    return null;
  }

  static Question _buildFallbackTypedQuestion({
    required QuestionType type,
    required String normalizedText,
    required String chapter,
    required String sourceUrl,
    required String id,
    required int orderIndex,
  }) {
    final sentences = _splitSentences(normalizedText);
    final firstSentence = sentences.first;

    switch (type) {
      case QuestionType.fillBlank:
        final term = _extractCandidateBlankTerm(
          firstSentence,
          fallbackHeading: chapter,
        );
        final stem = firstSentence.contains(term)
            ? firstSentence.replaceFirst(term, '________')
            : '关于「________」，其核心表述为：$firstSentence';
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.fillBlank,
          stem: stem,
          blankAnswers: [term],
          answerPoints: [AnswerPoint(title: '第 1 空', detail: term)],
          answerText: term,
          explanation: sourceUrl.isNotEmpty
              ? '原句依据：$firstSentence ｜ 资料来源：$sourceUrl'
              : '原句依据：$firstSentence',
          sourceUrl: sourceUrl,
        );
      case QuestionType.trueFalse:
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.trueFalse,
          stem: '判断正误：$firstSentence',
          options: const [
            QuestionOption(label: 'A', text: '正确'),
            QuestionOption(label: 'B', text: '错误'),
          ],
          correctOptionLabels: const ['A'],
          answerText: '正确答案：正确',
          explanation: sourceUrl.isNotEmpty
              ? '该表述与原文一致 ｜ 资料来源：$sourceUrl'
              : '该表述与原文一致',
          sourceUrl: sourceUrl,
        );
      case QuestionType.essay:
        final steps = <AnswerPoint>[
          for (var i = 0; i < sentences.length && i < 4; i++)
            AnswerPoint(
              title: '步骤 ${i + 1}：${_extractPointTitle(sentences[i], index: i + 1)}',
              detail: sentences[i],
            ),
        ];
        if (steps.length == 1) {
          steps.add(
            AnswerPoint(
              title: '步骤 2：总结归纳',
              detail: '结合「$chapter」的核心概念与适用条件给出完整结论。',
            ),
          );
        }
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.essay,
          stem: '【综合解答】请结合「$chapter」的相关资料，分步骤阐述其核心内容。',
          answerPoints: steps,
          answerText: steps.map((p) => '${p.title}\n${p.detail}').join('\n\n'),
          explanation: sourceUrl.isNotEmpty ? '资料来源：$sourceUrl' : '由网络资料分步提炼',
          sourceUrl: sourceUrl,
        );
      case QuestionType.singleChoice:
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: QuestionType.singleChoice,
          stem: '根据所学资料，下列哪项准确描述了「$chapter」的核心内容？',
          options: [
            QuestionOption(
              label: 'A',
              text: _summarizeSnippet(firstSentence, maxChars: 68),
            ),
            const QuestionOption(
              label: 'B',
              text: '与该专题核心机理完全相反的常规做法',
            ),
            const QuestionOption(
              label: 'C',
              text: '在任何场景下均可完全忽略该核心条件',
            ),
            const QuestionOption(
              label: 'D',
              text: '仅属于无关的外部附带现象，不涉及本质规律',
            ),
          ],
          correctOptionLabels: const ['A'],
          answerText: '正确答案：A',
          explanation: sourceUrl.isNotEmpty ? '资料来源：$sourceUrl' : '依据原文核心内容判断',
          sourceUrl: sourceUrl,
        );
      default:
        final pts = [
          for (var i = 0; i < sentences.length && i < 4; i++)
            AnswerPoint(
              title: _extractPointTitle(sentences[i], index: i + 1),
              detail: sentences[i],
            ),
        ];
        return Question(
          id: id,
          deckId: '',
          chapter: chapter,
          orderIndex: orderIndex,
          type: type,
          stem: type == QuestionType.termDefinition
              ? chapter
              : '简述关于「$chapter」的核心内容与记忆要点。',
          answerPoints: pts,
          answerText: pts.map((p) => '${p.title}\n${p.detail}').join('\n\n'),
          explanation: sourceUrl.isNotEmpty ? '资料来源：$sourceUrl' : '由网络资料提炼',
          sourceUrl: sourceUrl,
        );
    }
  }

  static String _extractCandidateBlankTerm(
    String sentence, {
    required String fallbackHeading,
  }) {
    final s = sentence.trim();
    // 1. 优先提取引号/书名号内的关键术语
    final quoteMatch = RegExp(r'[“「《]([^”」》]{2,16})[”」》]').firstMatch(s);
    if (quoteMatch != null) return quoteMatch.group(1)!.trim();

    // 2. 提取带括号缩写的专业术语（如 最大合成反应温度（MTSR））
    final acronymTerm =
        RegExp(r'([\u4e00-\u9fff]{2,12}[（\(][A-Za-z0-9\-/]{2,12}[）\)])')
            .firstMatch(s);
    if (acronymTerm != null) return acronymTerm.group(1)!.trim();

    // 3. 提取主语核心词（位于 是/指/能/可/通过/用于/包括/主要 之前）
    final subjectMatch = RegExp(
      r'^([^，,。；;：:\s]{2,14}?)(?:是指|指的是|是一|能够|可以|通过|用于|包括|主要|属于|具有|需要|必须)',
    ).firstMatch(s);
    if (subjectMatch != null) {
      final candidate = subjectMatch.group(1)!.trim();
      if (candidate.length >= 2) return candidate;
    }

    // 4. 提取首短语或回退至章节标题
    final firstClause = s.split(RegExp(r'[，,。；;：:]')).first.trim();
    if (firstClause.length >= 2 && firstClause.length <= 12) {
      return firstClause;
    }
    if (fallbackHeading.trim().length >= 2 &&
        fallbackHeading.trim().length <= 16) {
      return fallbackHeading.trim();
    }
    return firstClause.length > 8 ? firstClause.substring(0, 8) : firstClause;
  }

  static String _normalizeStemKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s，,。\.？?！!：:；;“”"‘’「」【】\(\)（）]'), '');
  }

  static List<_MaterialSection> _splitIntoKnowledgeSections(
    String text, {
    required String defaultTitle,
  }) {
    final lines = text.split('\n');
    final sections = <_MaterialSection>[];

    String currentHeading = defaultTitle;
    String currentUrl = '';
    final currentBuffer = <String>[];

    final mdHeadingRegex = RegExp(r'^(#{1,4})\s+(.+)$');
    final cnHeadingRegex = RegExp(
      r'^(?:[一二三四五六七八九十]+[、．\.]|\([一二三四五六七八九十]+\)|（[一二三四五六七八九十]+）|【[^】]{2,26}】)\s*(.*)$',
    );
    final sourceLineRegex = RegExp(r'^(?:来源链接|原文链接|URL)[：:]\s*(https?://\S+)$');

    void flushCurrent() {
      final rawChunk = currentBuffer.join('\n').trim();
      currentBuffer.clear();
      if (rawChunk.isEmpty) return;

      final paragraphs = <String>[];
      for (final block in rawChunk.split(RegExp(r'\n\s*\n+'))) {
        final trimmedBlock = block.trim();
        if (trimmedBlock.isEmpty) continue;
        // 保留多行列表项各自独立，方便提炼分点
        final subLines = trimmedBlock
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (subLines.length >= 2 && subLines.every(_isBulletOrNumberedLine)) {
          paragraphs.addAll(subLines);
        } else {
          paragraphs.add(subLines.join('\n'));
        }
      }

      if (paragraphs.isNotEmpty) {
        sections.add(
          _MaterialSection(
            heading: currentHeading,
            bodyParagraphs: paragraphs,
            sectionSourceUrl: currentUrl,
          ),
        );
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        currentBuffer.add('');
        continue;
      }

      final srcMatch = sourceLineRegex.firstMatch(line);
      if (srcMatch != null) {
        currentUrl = srcMatch.group(1)!.trim();
        continue;
      }

      final mdMatch = mdHeadingRegex.firstMatch(line);
      if (mdMatch != null) {
        flushCurrent();
        currentHeading = _cleanHeadingLabel(mdMatch.group(2)!);
        currentUrl = '';
        continue;
      }

      // 识别短标题行（无句末句号且符合中文序号或【标题】格式）
      if (line.length <= 34 &&
          !line.endsWith('。') &&
          !line.endsWith('；') &&
          cnHeadingRegex.hasMatch(line)) {
        flushCurrent();
        currentHeading = _cleanHeadingLabel(line);
        currentUrl = '';
        continue;
      }

      currentBuffer.add(line);
    }

    flushCurrent();
    return sections;
  }

  static Question? _buildSubjectiveCardFromSection(
    _MaterialSection section, {
    required int index,
    required String idPrefix,
    required String chapter,
    required String sourceUrl,
  }) {
    final fullBody = section.bodyParagraphs.join('\n').trim();
    if (fullBody.length < 8) return null;

    final heading = _cleanHeadingLabel(section.heading);

    // 1. 检测是否为典型的「名词定义型」段落（如 "XXX是指..." / "XXX（...）是一种..."）
    final defMatch = RegExp(
      r'^([^\n，。；：:]{2,20}?(?:[（\(][A-Za-z0-9\-/\s]{2,16}[）\)])?)\s*(?:是指|指的是|定义为|又称|简称|是一种|是一类|系指)(.+)$',
      dotAll: true,
    ).firstMatch(section.bodyParagraphs.first);

    // 提取分点 AnswerPoints
    final points = <AnswerPoint>[];

    // 优先检查列表项或「要点：阐述」格式
    final bulletLines = <String>[];
    for (final p in section.bodyParagraphs) {
      for (final l in p.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty)) {
        if (_isBulletOrNumberedLine(l) || _hasColonKeyPoint(l)) {
          bulletLines.add(l);
        }
      }
    }

    if (bulletLines.length >= 2) {
      for (var i = 0; i < bulletLines.length && i < 6; i++) {
        points.add(_parseLineToAnswerPoint(bulletLines[i], index: i + 1));
      }
    } else {
      // 按核心句子提炼 2~4 个结构化记忆点
      final sentences = _splitSentences(fullBody);
      for (var i = 0; i < sentences.length && i < 4; i++) {
        final s = sentences[i];
        if (s.isEmpty) continue;
        if (i == 0 && defMatch != null) {
          points.add(AnswerPoint(title: '核心定义', detail: s));
        } else {
          points.add(_parseLineToAnswerPoint(s, index: i + 1));
        }
      }
    }

    if (points.isEmpty) {
      points.add(AnswerPoint(title: '核心要点', detail: fullBody));
    }

    // 决定题型与自然设问题干
    QuestionType qType;
    String stem;

    if (defMatch != null && bulletLines.length < 3) {
      qType = QuestionType.termDefinition;
      final detectedTerm = _cleanHeadingLabel(defMatch.group(1)!);
      stem = detectedTerm.isNotEmpty ? detectedTerm : heading;
    } else if (heading.endsWith('？') || heading.endsWith('?')) {
      qType = QuestionType.thinking;
      stem = heading;
    } else if (RegExp(r'(?:为什么|原因|机理|机制|特点|特征|影响|风险|意义)').hasMatch(heading)) {
      qType = QuestionType.thinking;
      stem = _composeNaturalQuestionStem(heading, chapter: chapter);
    } else if (heading.length >= 2 &&
        heading.length <= 14 &&
        points.length <= 2 &&
        !heading.contains(' ')) {
      qType = QuestionType.termDefinition;
      stem = heading;
    } else {
      qType = QuestionType.shortAnswer;
      stem = _composeNaturalQuestionStem(heading, chapter: chapter);
    }

    final answerText =
        points.map((p) => '${p.title}\n${p.detail}').join('\n\n');
    final initials = points.map((p) => p.title.charactersSafeFirst).join('');
    final explanationParts = <String>[];
    if (points.length >= 2) {
      explanationParts.add(
        '速记骨架：${points.map((p) => p.title).join(' → ')}'
        '${initials.length >= 2 ? '（首字“$initials”）' : ''}',
      );
    }
    if (sourceUrl.isNotEmpty) {
      explanationParts.add('资料来源：$sourceUrl');
    }

    return Question(
      id: idPrefix,
      deckId: '',
      chapter: chapter,
      orderIndex: index,
      type: qType,
      stem: stem,
      answerPoints: points,
      answerText: answerText,
      explanation: explanationParts.join(' ｜ '),
      sourceUrl: sourceUrl,
    );
  }

  static Question? _buildSelfTestChoiceQuestion({
    required List<({String term, String summary, String url})> concepts,
    required int index,
    required String id,
    required String chapter,
    required String sourceUrl,
  }) {
    if (concepts.length < 4) return null;
    final target = concepts[0];
    final distractors = concepts.skip(1).take(3).toList();

    final labels = ['A', 'B', 'C', 'D'];
    final correctSlot = index % 4;
    final options = <QuestionOption>[];
    var dIdx = 0;

    for (var slot = 0; slot < 4; slot++) {
      if (slot == correctSlot) {
        options.add(
          QuestionOption(label: labels[slot], text: target.summary),
        );
      } else {
        final d = distractors[dIdx++];
        options.add(
          QuestionOption(label: labels[slot], text: d.summary),
        );
      }
    }

    final correctLabel = labels[correctSlot];
    final cardUrl = target.url.isNotEmpty ? target.url : sourceUrl;

    return Question(
      id: id,
      deckId: '',
      chapter: chapter,
      orderIndex: index,
      type: QuestionType.singleChoice,
      stem: '根据所学资料，下列哪项准确描述了「${target.term}」的核心内容？',
      options: options,
      correctOptionLabels: [correctLabel],
      answerText: '正确答案：$correctLabel',
      explanation:
          '其余干扰项分别对应：${distractors.map((d) => '「${d.term}」').join('、')}。',
      sourceUrl: cardUrl,
    );
  }

  static String _composeNaturalQuestionStem(
    String heading, {
    required String chapter,
  }) {
    final clean = _cleanHeadingLabel(heading);
    if (clean.isEmpty) {
      return '简述「$chapter」的核心知识点与记忆要点。';
    }
    if (clean.endsWith('？') || clean.endsWith('?')) {
      return clean;
    }
    if (clean.startsWith('简述') ||
        clean.startsWith('试述') ||
        clean.startsWith('为什么') ||
        clean.startsWith('如何')) {
      return clean.endsWith('。') ? clean : '$clean？';
    }
    if (RegExp(r'(?:特点|特征|原则|措施|要点|条件|因素|分类|步骤|流程|方法|作用|意义)$')
        .hasMatch(clean)) {
      final prefix =
          (clean != chapter && !clean.contains(chapter) && chapter.length <= 14)
              ? '$chapter中，'
              : '';
      return '$prefix$clean主要包括哪些核心内容？';
    }
    return '简述关于「$clean」的核心要点与关键内容。';
  }

  static AnswerPoint _parseLineToAnswerPoint(String rawLine, {required int index}) {
    final stripped = rawLine
        .replaceFirst(
          RegExp(r'^(?:[\-\*•·]|\d+[\.\、\)]|\(\d+\)|[①②③④⑤⑥⑦⑧⑨⑩])\s*'),
          '',
        )
        .replaceAll('**', '')
        .trim();

    final colonMatch = RegExp(r'^([^：:\n]{2,18})\s*[：:]\s*(.+)$', dotAll: true)
        .firstMatch(stripped);
    if (colonMatch != null) {
      final title = colonMatch.group(1)!.trim();
      final detail = colonMatch.group(2)!.trim();
      if (title.isNotEmpty && detail.isNotEmpty) {
        return AnswerPoint(title: title, detail: detail);
      }
    }

    return AnswerPoint(
      title: _extractPointTitle(stripped, index: index),
      detail: stripped,
    );
  }

  static String _extractPointTitle(String sentence, {required int index}) {
    final clean = sentence
        .replaceAll(RegExp(r'^[\-\*•\d\.\、\(\)（）①②③④⑤⑥\s]+'), '')
        .trim();
    if (clean.isEmpty) return '要点 $index';

    final firstClause = clean.split(RegExp(r'[，,。；;：:]')).first.trim();
    if (firstClause.length >= 2 && firstClause.length <= 14) {
      return firstClause;
    }
    if (firstClause.length > 14) {
      return firstClause.substring(0, 12).trim();
    }
    return '核心要点 $index';
  }

  static String _extractKeyPhraseFromSentence(
    String paragraph, {
    required String fallback,
  }) {
    final first = paragraph.split(RegExp(r'[。！？\n]')).first.trim();
    final clause = first.split(RegExp(r'[，,；;：:]')).first.trim();
    if (clause.length >= 3 && clause.length <= 20) {
      return clause;
    }
    return fallback;
  }

  static bool _isBulletOrNumberedLine(String line) {
    return RegExp(
      r'^(?:[\-\*•·]|\d+[\.\、\)]|\(\d+\)|[①②③④⑤⑥⑦⑧⑨⑩])\s*\S+',
    ).hasMatch(line.trim());
  }

  static bool _hasColonKeyPoint(String line) {
    return RegExp(r'^[^：:\n]{2,16}[：:]\s*\S+').hasMatch(line.trim());
  }

  static List<String> _splitSentences(String text) {
    final parts = text
        .split(RegExp(r'(?<=[。！？!?；;])\s*|\n+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 4)
        .toList();
    return parts.isNotEmpty ? parts : [text.trim()];
  }

  static String _cleanHeadingLabel(String raw) {
    return raw
        .replaceAll(RegExp(r'^#{1,6}\s*'), '')
        .replaceAll(RegExp(r'^[【\[]|[】\]]$'), '')
        .replaceFirst(
          RegExp(
            r'^(?:[一二三四五六七八九十]+[、．\.]|\([一二三四五六七八九十]+\)|（[一二三四五六七八九十]+）)\s*',
          ),
          '',
        )
        .replaceAll('**', '')
        .trim();
  }

  // ---------------------------------------------------------------------------
  // 5. OpenAI 兼容大模型接口调用与 JSON 解析辅助
  // ---------------------------------------------------------------------------

  Future<String> _callOpenAiChatCompletion({
    required AppSettings settings,
    required String systemPrompt,
    required String userPrompt,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    var base = settings.aiBaseUrl.trim();
    if (base.isEmpty) {
      base = settings.aiPreset.defaultBaseUrl;
    }
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final endpoint = base.endsWith('/chat/completions')
        ? base
        : '$base/chat/completions';

    final model = settings.aiModel.trim().isEmpty
        ? settings.aiPreset.defaultModel
        : settings.aiModel.trim();

    final resp = await _client
        .post(
          Uri.parse(endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${settings.aiApiKey.trim()}',
          },
          body: jsonEncode({
            'model': model,
            'temperature': 0.4,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPrompt},
            ],
          }),
        )
        .timeout(timeout);

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('AI 接口响应异常（HTTP ${resp.statusCode}）');
    }

    final decoded = jsonDecode(_decodeUtf8(resp));
    if (decoded is Map) {
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty) {
        final msg = (choices.first as Map?)?['message'];
        final content = (msg as Map?)?['content'];
        if (content != null) {
          return content.toString();
        }
      }
    }
    throw Exception('未能解析 AI 接口返回内容');
  }

  /// 解析大模型返回的题目 JSON（支持 fillBlank 的 `blankAnswers`/`blanks`、
  /// trueFalse 默认选项补全、essay 分步 `answerPoints` 以及 `targetTypes` 强过滤）
  static List<Question> parseAiQuestionsJson(
    String rawText, {
    required String chapterName,
    required String sourceUrl,
    Set<QuestionType>? targetTypes,
  }) {
    var cleaned = rawText.trim();
    cleaned = cleaned
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();

    dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      final startBracket = cleaned.indexOf('[');
      final endBracket = cleaned.lastIndexOf(']');
      if (startBracket >= 0 && endBracket > startBracket) {
        try {
          decoded = jsonDecode(cleaned.substring(startBracket, endBracket + 1));
        } catch (_) {
          return const [];
        }
      } else {
        return const [];
      }
    }

    List? rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map && decoded['questions'] is List) {
      rawList = decoded['questions'] as List;
    }
    if (rawList == null) return const [];

    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    final questions = <Question>[];
    var idx = 0;

    for (final item in rawList.whereType<Map>()) {
      final map = Map<String, dynamic>.from(item);
      var stem = (map['stem'] ?? '').toString().trim();
      if (stem.isEmpty) continue;

      final qType = QuestionType.fromString((map['type'] ?? 'thinking').toString());
      if (targetTypes != null &&
          targetTypes.isNotEmpty &&
          !targetTypes.contains(qType)) {
        continue;
      }

      // 兼容提取 blankAnswers / blanks / blank_answers
      final rawBlankField =
          map['blankAnswers'] ?? map['blanks'] ?? map['blank_answers'];
      final extractedBlanks = <String>[];
      if (rawBlankField is List) {
        for (final entry in rawBlankField) {
          final v = entry.toString().trim();
          if (v.isNotEmpty) extractedBlanks.add(v);
        }
      } else if (rawBlankField is String && rawBlankField.trim().isNotEmpty) {
        extractedBlanks.addAll(
          Question.parseBlankAnswersFromText(rawBlankField),
        );
      }

      // 兼容解答题 steps 字段转为 answerPoints
      var rawAnswerPoints = map['answerPoints'];
      if ((rawAnswerPoints == null ||
              (rawAnswerPoints is List && rawAnswerPoints.isEmpty)) &&
          map['steps'] is List) {
        final stepsList = map['steps'] as List;
        final converted = <Map<String, String>>[];
        for (var sIdx = 0; sIdx < stepsList.length; sIdx++) {
          final s = stepsList[sIdx];
          if (s is Map) {
            converted.add({
              'title': (s['title'] ?? '步骤 ${sIdx + 1}').toString(),
              'detail': (s['detail'] ?? s['content'] ?? '').toString(),
            });
          } else {
            final text = s.toString().trim();
            if (text.isNotEmpty) {
              converted.add({
                'title': '步骤 ${sIdx + 1}',
                'detail': text,
              });
            }
          }
        }
        rawAnswerPoints = converted;
      }

      if (qType == QuestionType.fillBlank &&
          !Question.blankPlaceholderPattern.hasMatch(stem)) {
        stem = '$stem（________）';
      }

      var q = Question.fromJson({
        ...map,
        'type': qType.name,
        'stem': stem,
        'blankAnswers': extractedBlanks,
        if (rawAnswerPoints != null) 'answerPoints': rawAnswerPoints,
        'id': 'web_ai_${nowMicros}_$idx',
        'deckId': '',
        'chapter': chapterName,
        'orderIndex': idx,
        'sourceUrl': (map['sourceUrl'] ?? '').toString().trim().isNotEmpty
            ? map['sourceUrl']
            : sourceUrl,
      });

      // 补全填空题 blankAnswers
      if (q.type == QuestionType.fillBlank && q.blankAnswers.isEmpty) {
        final fallbackBlanks = q.effectiveBlankAnswers;
        if (fallbackBlanks.isNotEmpty) {
          q = q.copyWith(blankAnswers: fallbackBlanks);
        }
      }

      // 补全判断题默认 A/B 选项与正确标签
      if (q.type == QuestionType.trueFalse) {
        final opts = q.effectiveOptions;
        var correctLabels = q.correctOptionLabels;
        if (correctLabels.isEmpty) {
          final tfVal = q.trueFalseCorrectValue ??
              (map['isTrue'] is bool ? map['isTrue'] as bool : null);
          if (tfVal != null) {
            correctLabels = [tfVal ? 'A' : 'B'];
          }
        }
        q = q.copyWith(options: opts, correctOptionLabels: correctLabels);
      }

      // 补全解答题分步要点
      if (q.type == QuestionType.essay && q.answerPoints.isEmpty) {
        final parsedPts = q.effectiveAnswerPoints;
        if (parsedPts.isNotEmpty) {
          q = q.copyWith(answerPoints: parsedPts);
        }
      }

      final syncedAnswerText = q.answerText.trim().isNotEmpty
          ? q.answerText.trim()
          : (q.type == QuestionType.fillBlank && q.effectiveBlankAnswers.isNotEmpty
              ? q.displayAnswerSummary
              : (q.answerPoints.isNotEmpty
                  ? q.answerPoints
                      .map((p) => '${p.title}\n${p.detail}')
                      .join('\n\n')
                  : (q.correctOptionLabels.isNotEmpty
                      ? '正确答案：${q.correctOptionLabels.join('、')}'
                      : '')));

      questions.add(q.copyWith(answerText: syncedAnswerText));
      idx++;
    }

    return questions;
  }

  // ---------------------------------------------------------------------------
  // 6. 通用文本与编码工具
  // ---------------------------------------------------------------------------

  static String _decodeUtf8(http.Response response) {
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static String _stripHtmlFragment(String rawHtml) {
    if (rawHtml.trim().isEmpty) return '';
    final fragment = html_parser.parseFragment(rawHtml);
    return _cleanInlineWhitespace(fragment.text ?? '');
  }

  static String _cleanInlineWhitespace(
    String text, {
    bool preserveNewlines = false,
  }) {
    if (preserveNewlines) {
      return text
          .replaceAll('\r\n', '\n')
          .split('\n')
          .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
          .join('\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
    }
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _normalizeMultilineText(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _summarizeSnippet(String text, {int maxChars = 150}) {
    final singleLine = _cleanInlineWhitespace(text);
    if (singleLine.length <= maxChars) return singleLine;
    return '${singleLine.substring(0, maxChars).trim()}…';
  }

  static String _deriveTitleFromTextOrUrl(String content, String url) {
    for (final rawLine in content.split('\n')) {
      final cleaned = _cleanHeadingLabel(rawLine);
      if (cleaned.length >= 2 && cleaned.length <= 42) {
        return cleaned;
      }
    }
    return _fallbackTitleFromUrl(url);
  }

  static String _fallbackTitleFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return '网页导入资料';
    final lastSeg = uri.pathSegments.where((s) => s.trim().isNotEmpty).lastOrNull;
    if (lastSeg != null && lastSeg.isNotEmpty) {
      final decoded = Uri.decodeComponent(lastSeg)
          .replaceAll(RegExp(r'\.(html?|htm|php|aspx|jsp)$', caseSensitive: false), '')
          .replaceAll('_', ' ')
          .trim();
      if (decoded.isNotEmpty && decoded.length <= 40) {
        return decoded;
      }
    }
    return '${uri.host} 网页资料';
  }
}

class _MaterialSection {
  final String heading;
  final List<String> bodyParagraphs;
  final String sectionSourceUrl;

  const _MaterialSection({
    required this.heading,
    required this.bodyParagraphs,
    this.sectionSourceUrl = '',
  });
}

class _MaterialFact {
  final String term;
  final String detail;
  final String fullSentence;
  final String sectionHeading;
  final String sourceUrl;
  final bool isDefinition;
  final bool isBullet;

  const _MaterialFact({
    required this.term,
    required this.detail,
    required this.fullSentence,
    required this.sectionHeading,
    this.sourceUrl = '',
    this.isDefinition = false,
    this.isBullet = false,
  });
}

extension _FirstCharSafe on String {
  String get charactersSafeFirst {
    final t = trim();
    if (t.isEmpty) return '';
    return String.fromCharCode(t.runes.first);
  }
}
