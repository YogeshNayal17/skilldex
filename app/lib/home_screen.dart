import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'detail_screen.dart';

class _Filter {
  const _Filter.view(this.key, this.label) : isTopic = false;
  const _Filter.topic(this.key, this.label) : isTopic = true;

  final String key;
  final String label;
  final bool isTopic;
}

const _views = [
  _Filter.view('all-time', 'All time'),
  _Filter.view('trending', 'Trending'),
  _Filter.view('hot', 'Hot'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  List<_Filter> _filters = _views;
  _Filter _filter = _views.first;
  String _query = '';

  List<Skill> _skills = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadTopics();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadTopics() async {
    try {
      final topics = await Api.topics();
      if (!mounted) return;
      setState(
        () => _filters = [
          ..._views,
          for (final t in topics) _Filter.topic(t.slug, t.shortTitle),
        ],
      );
    } catch (_) {
      // Topics are optional; the leaderboard views still work without them.
    }
  }

  bool get _searching => _query.length >= 2;

  Future<void> _reload() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
      _skills = [];
      _page = 0;
      _hasMore = false;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    try {
      List<Skill> skills;
      var hasMore = false;
      if (_searching) {
        skills = await Api.search(_query);
      } else if (_filter.isTopic) {
        skills = await Api.topic(_filter.key);
      } else {
        final page = await Api.leaderboard(_filter.key, 0);
        skills = page.skills;
        hasMore = page.hasMore;
      }
      if (id != _requestId || !mounted) return;
      setState(() {
        _skills = skills;
        _hasMore = hasMore;
      });
    } catch (e) {
      if (id != _requestId || !mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (id == _requestId && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore || _searching || _filter.isTopic) return;
    final id = _requestId;
    setState(() => _loading = true);
    try {
      final page = await Api.leaderboard(_filter.key, _page + 1);
      if (id != _requestId || !mounted) return;
      setState(() {
        _page++;
        _skills = [..._skills, ...page.skills];
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (id == _requestId && mounted) setState(() => _hasMore = false);
    } finally {
      if (id == _requestId && mounted) setState(() => _loading = false);
    }
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels > pos.maxScrollExtent - 600) _loadMore();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = value.trim();
      if (q == _query) return;
      final wasSearching = _searching;
      _query = q;
      if (_searching || wasSearching) _reload();
    });
  }

  void _selectFilter(_Filter f) {
    if (f == _filter && !_searching) return;
    _searchController.clear();
    _query = '';
    _filter = f;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SkillDex'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SearchBar(
                  controller: _searchController,
                  hintText: 'Search skills',
                  leading: const Icon(Icons.search),
                  elevation: const WidgetStatePropertyAll(0),
                  onChanged: _onQueryChanged,
                  trailing: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          _onQueryChanged('');
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final f = _filters[i];
                    return Center(
                      child: FilterChip(
                        label: Text(f.label),
                        selected: !_searching && f == _filter,
                        onSelected: (_) => _selectFilter(f),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      body: RefreshIndicator(onRefresh: _reload, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_error != null && _skills.isEmpty) {
      return _Message(
        icon: Icons.cloud_off,
        text: _error!,
        action: FilledButton(onPressed: _reload, child: const Text('Retry')),
      );
    }
    if (_loading && _skills.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_skills.isEmpty) {
      return _Message(
        icon: Icons.search_off,
        text: _searching ? 'No skills match "$_query"' : 'No skills found',
      );
    }
    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _skills.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == _skills.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final showRank = !_searching && !_filter.isTopic;
        return _SkillTile(skill: _skills[i], rank: showRank ? i + 1 : null);
      },
    );
  }
}

class _SkillTile extends StatelessWidget {
  const _SkillTile({required this.skill, this.rank});

  final Skill skill;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = skill.description != null
        ? '${skill.source}\n${skill.description}'
        : skill.source;
    return ListTile(
      leading: rank != null
          ? SizedBox(
              width: 36,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            )
          : null,
      title: Row(
        children: [
          Flexible(
            child: Text(
              skill.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (skill.isOfficial) ...[
            const SizedBox(width: 4),
            Icon(Icons.verified, size: 16, color: theme.colorScheme.primary),
          ],
        ],
      ),
      subtitle: Text(
        subtitle,
        maxLines: skill.description != null ? 3 : 1,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: skill.description != null,
      trailing: skill.installs != null
          ? Text(
              formatCount(skill.installs!),
              style: theme.textTheme.labelMedium,
            )
          : const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => DetailScreen(skill: skill))),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 80),
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center),
        if (action != null) ...[
          const SizedBox(height: 16),
          Center(child: action),
        ],
      ],
    );
  }
}
