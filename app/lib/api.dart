import 'dart:convert';

import 'package:http/http.dart' as http;

const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://skill-app-production-a6f3a91e.up.railway.app',
);

class Skill {
  Skill({
    required this.id,
    required this.source,
    required this.slug,
    required this.name,
    this.installs,
    this.description,
    this.isOfficial = false,
  });

  final String id;
  final String source;
  final String slug;
  final String name;
  final int? installs;
  final String? description;
  final bool isOfficial;

  factory Skill.fromJson(Map<String, dynamic> j) => Skill(
    id: j['id'] as String,
    source: j['source'] as String,
    slug: j['slug'] as String,
    name: j['name'] as String,
    installs: j['installs'] as int?,
    description: j['description'] as String?,
    isOfficial: j['isOfficial'] == true,
  );
}

class Topic {
  Topic({required this.slug, required this.title, required this.count});

  final String slug;
  final String title;
  final int count;

  String get shortTitle => title.replaceAll(RegExp(r'\s+skills$'), '');

  factory Topic.fromJson(Map<String, dynamic> j) => Topic(
    slug: j['slug'] as String,
    title: j['title'] as String,
    count: j['count'] as int? ?? 0,
  );
}

class Audit {
  Audit(this.provider, this.status);

  final String provider;
  final String status;
}

class SkillDetail {
  SkillDetail.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      source = j['source'] as String,
      name = j['name'] as String,
      url = j['url'] as String,
      topics = [
        for (final t in j['topics'] as List) (t as Map)['title'] as String,
      ],
      installCommand = j['installCommand'] as String?,
      summaryHtml = j['summaryHtml'] as String? ?? '',
      skillMdHtml = j['skillMdHtml'] as String? ?? '',
      installs = j['installs'] as String?,
      repositoryUrl = (j['repository'] as Map?)?['url'] as String?,
      githubStars = j['githubStars'] as String?,
      firstSeen = j['firstSeen'] as String?,
      audits = [
        for (final a in j['audits'] as List)
          Audit((a as Map)['provider'] as String, a['status'] as String),
      ];

  final String id;
  final String source;
  final String name;
  final String url;
  final List<String> topics;
  final String? installCommand;
  final String summaryHtml;
  final String skillMdHtml;
  final String? installs;
  final String? repositoryUrl;
  final String? githubStars;
  final String? firstSeen;
  final List<Audit> audits;
}

class SkillPage {
  SkillPage(this.skills, this.hasMore);

  final List<Skill> skills;
  final bool hasMore;
}

class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class Api {
  static final _client = http.Client();

  static Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, String>? query,
  ]) async {
    final uri = Uri.parse('$apiBaseUrl$path').replace(queryParameters: query);
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw ApiException('Could not reach the server. Check your connection.');
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw ApiException(body['error'] as String? ?? 'Request failed');
    }
    return body;
  }

  static List<Skill> _skills(Map<String, dynamic> body) => [
    for (final s in body['skills'] as List)
      Skill.fromJson(s as Map<String, dynamic>),
  ];

  static Future<SkillPage> leaderboard(String view, int page) async {
    final body = await _get('/api/skills', {'view': view, 'page': '$page'});
    return SkillPage(_skills(body), body['hasMore'] == true);
  }

  static Future<List<Skill>> search(String q) async =>
      _skills(await _get('/api/search', {'q': q}));

  static Future<List<Topic>> topics() async {
    final body = await _get('/api/topics');
    return [
      for (final t in body['topics'] as List)
        Topic.fromJson(t as Map<String, dynamic>),
    ];
  }

  static Future<List<Skill>> topic(String slug) async =>
      _skills(await _get('/api/topics/${Uri.encodeComponent(slug)}'));

  static Future<SkillDetail> skill(String id) async =>
      SkillDetail.fromJson(await _get('/api/skill/$id'));
}

String formatCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}
