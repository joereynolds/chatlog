import 'package:flutter/material.dart';

import 'activity_screen.dart';
import 'chat_editor.dart';
import 'chat_screen.dart';
import 'export.dart';
import 'models.dart';
import 'store.dart';
import 'widgets.dart';

const _suggestions = ['Meditation', 'Gym', 'Bouldering', 'Stretching'];

/// The list of chats, with search across every log.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final LogStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  bool _searching = false;
  List<Entry> _hits = const [];

  LogStore get _store => widget.store;
  String get _query => _search.text.trim();

  @override
  void initState() {
    super.initState();
    _store.addListener(_runSearch);
  }

  @override
  void dispose() {
    _store.removeListener(_runSearch);
    _search.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final query = _query;
    final hits = query.isEmpty
        ? const <Entry>[]
        : await _store.entries(query: query, limit: 100);
    // A slower, older search must not replace the results of a newer one.
    if (mounted && query == _query) setState(() => _hits = hits);
  }

  void _closeSearch() {
    _search.clear();
    setState(() {
      _searching = false;
      _hits = const [];
    });
  }

  void _openChat(int id, {String filter = ''}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          ChatScreen(store: _store, chatId: id, initialFilter: filter),
    ),
  );

  Future<void> _newChat() async {
    final id = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => ChatEditor(store: _store)),
    );
    if (id != null && mounted) _openChat(id);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_searching,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _closeSearch();
    },
    child: Scaffold(
      appBar: _searching
          ? AppBar(
              leading: BackButton(onPressed: _closeSearch),
              title: TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search all logs',
                  border: InputBorder.none,
                ),
                onChanged: (_) => _runSearch(),
              ),
            )
          : AppBar(
              title: const Text('Log Chat'),
              actions: [
                IconButton(
                  tooltip: 'Activity',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ActivityScreen(store: _store),
                    ),
                  ),
                  icon: const Icon(Icons.bar_chart),
                ),
                IconButton(
                  tooltip: 'Search',
                  onPressed: () => setState(() => _searching = true),
                  icon: const Icon(Icons.search),
                ),
                PopupMenuButton<void>(
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      onTap: () => exportCsv(context, _store),
                      child: const Text('Export all as CSV'),
                    ),
                  ],
                ),
              ],
            ),
      floatingActionButton: _searching
          ? null
          : FloatingActionButton(
              tooltip: 'New log',
              onPressed: _newChat,
              child: const Icon(Icons.add_comment_outlined),
            ),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, _) =>
            _store.chats.isEmpty ? _Welcome(store: _store) : _list(context),
      ),
    ),
  );

  Widget _list(BuildContext context) {
    final query = _query;
    final chats = _store.chats
        .where((c) => c.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
    if (chats.isEmpty && _hits.isEmpty) {
      return const Center(child: Text('Nothing found'));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: chats.length + _hits.length,
      itemBuilder: (context, i) {
        if (i < chats.length) {
          final chat = chats[i];
          return _ChatTile(
            chat: chat,
            subtitle: chat.lastBody ?? 'Say something to ${chat.name}',
            at: chat.lastAt,
            onTap: () => _openChat(chat.id),
          );
        }
        final hit = _hits[i - chats.length];
        final chat = _store.chat(hit.chatId);
        if (chat == null) return const SizedBox.shrink();
        return _ChatTile(
          chat: chat,
          subtitle: hit.body,
          at: hit.at,
          onTap: () => _openChat(chat.id, filter: query),
        );
      },
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.subtitle,
    required this.at,
    required this.onTap,
  });

  final Chat chat;
  final String subtitle;
  final DateTime? at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    final day = at == null ? null : dayLabel(at);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(chat.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        subtitle.replaceAll('\n', ' '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: at == null
          ? null
          : Text(day == 'Today' ? timeLabel(context, at) : day!),
      onTap: onTap,
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.store});

  final LogStore store;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Text(
            'Who do you want to talk to?',
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Each log is a chat. Start with one of these, or make your own.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final name in _suggestions)
                ActionChip(
                  label: Text(name),
                  onPressed: () => store.addChat(name),
                ),
              ActionChip(
                label: const Text('Add all four'),
                onPressed: () async {
                  for (final name in _suggestions) {
                    await store.addChat(name);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
