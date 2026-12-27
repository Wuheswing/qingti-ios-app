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
  /// - `useAi == false`：免 Key 本地规则智能切分标题层级、定义句与要点段落生成背题/自测卡片。
  Future<List<Question>> convertMaterialsToQuestions({
    required String topicTitle,
    required String combinedContent,
    required String sourceUrl,
    required AppSettings settings,
    required bool useAi,
    int targetCount = 8,
  }) async {
    final cleanContent = combinedContent.trim();
    if (cleanContent.isEmpty) {
      throw const FormatException('待转换的资料内容为空，请先检索勾选资料或抓取网页正文。');
    }

    final safeCount = targetCount.clamp(1, 25);
    final chapterName =
        topicTitle.trim().isEmpty ? '网络资料精编' : topicTitle.trim();

    if (useAi) {
      if (!settings.hasAiKey) {
        throw StateError(
          '尚未配置 AI API Key。请前往「设置」填写 API Key，或直接使用「⚡ 免 Key 本地规则一键转题卡」。',
        );
      }

      final truncatedMaterial = cleanContent.length > 7500
          ? '${cleanContent.substring(0, 7500)}\n...(后略)'
          : cleanContent;

      final systemPrompt =
          '你是专业考试命题专家。请根据用户提供的学习资料，提炼生成 $safeCount 道高质量复习题卡（包含带分点 answerPoints 的简答题/思考题/名词解释，以及适量单选题）。\n'
          '必须严格只输出合法的 JSON 数组（不要加任何多余解释文字），数组中每个元素结构如下：\n'
          '[\n'
          '  {\n'
          '    "type": "shortAnswer | thinking | termDefinition | singleChoice",\n'
          '    "stem": "题干内容",\n'
          '    "options": [{"label": "A", "text": "选项A"}, {"label": "B", "text": "选项B"}, {"label": "C", "text": "选项C"}, {"label": "D", "text": "选项D"}],\n'
          '    "correctOptionLabels": ["A"],\n'
          '    "answerPoints": [{"title": "要点标题(4-12字)", "detail": "具体阐述内容"}],\n'
          '    "answerText": "完整参考答案文本",\n'
          '    "explanation": "解析或记忆口诀"\n'
          '  }\n'
          ']\n'
          '注意：主观题（shortAnswer/thinking/termDefinition）必须提供 2~4 个清晰的 answerPoints，options 留空数组；单选题（singleChoice）必须提供 A/B/C/D 四个选项和 correctOptionLabels。';

      final userPrompt =
          '专题名称：$chapterName\n'
          '参考来源：$sourceUrl\n'
          '目标题量：$safeCount 题\n\n'
          '资料正文：\n$truncatedMaterial';

      final rawReply = await _callOpenAiChatCompletion(
        settings: settings,
        systemPrompt: systemPrompt,
        userPrompt: userPrompt,
        timeout: const Duration(seconds: 40),
      );

      final parsedAiQuestions = _parseAiQuestionsJson(
        rawReply,
        chapterName: chapterName,
        sourceUrl: sourceUrl,
      );

      if (parsedAiQuestions.isNotEmpty) {
        return parsedAiQuestions;
      }
      // 若大模型返回格式异常，自动兜底采用本地规则保证出题成功
    }

    return buildRuleBasedQuestions(
      topicTitle: chapterName,
      combinedContent: cleanContent,
      sourceUrl: sourceUrl,
      targetCount: safeCount,
    );
  }

  /// 免 Key 本地规则建库引擎：
  /// 按正文标题层级、定义句、列表与要点段落智能切分为结构化 `Question` 卡片（附带 `sourceUrl` 溯源）
  static List<Question> buildRuleBasedQuestions({
    required String topicTitle,
    required String combinedContent,
    required String sourceUrl,
    int targetCount = 8,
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
        // 先保留有列表聚合的块，或按 2 段一组切分长文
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

    final questions = <Question>[];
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

    // 若知识点充足且还有题量余量（或已有 >= 4 张主观卡时穿插 1 道自测单选题），补充客观自测卡
    if (conceptPairsForQuiz.length >= 4 && questions.length < safeTarget) {
      final choiceCard = _buildSelfTestChoiceQuestion(
        concepts: conceptPairsForQuiz,
        index: questions.length,
        id: 'web_rule_${nowMicros}_choice_${questions.length}',
        chapter: chapter,
        sourceUrl: cleanUrl,
      );
      if (choiceCard != null) {
        questions.add(choiceCard);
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

    return questions.take(safeTarget).toList();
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

  static List<Question> _parseAiQuestionsJson(
    String rawText, {
    required String chapterName,
    required String sourceUrl,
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
      final stem = (map['stem'] ?? '').toString().trim();
      if (stem.isEmpty) continue;

      final q = Question.fromJson({
        ...map,
        'id': 'web_ai_${nowMicros}_$idx',
        'deckId': '',
        'chapter': chapterName,
        'orderIndex': idx,
        'sourceUrl': (map['sourceUrl'] ?? '').toString().trim().isNotEmpty
            ? map['sourceUrl']
            : sourceUrl,
      });

      final syncedAnswerText = q.answerText.trim().isNotEmpty
          ? q.answerText.trim()
          : (q.answerPoints.isNotEmpty
              ? q.answerPoints.map((p) => '${p.title}\n${p.detail}').join('\n\n')
              : (q.correctOptionLabels.isNotEmpty
                  ? '正确答案：${q.correctOptionLabels.join('、')}'
                  : ''));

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

extension _FirstCharSafe on String {
  String get charactersSafeFirst {
    final t = trim();
    if (t.isEmpty) return '';
    return String.fromCharCode(t.runes.first);
  }
}
