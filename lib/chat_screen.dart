import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'chat_editor.dart';
import 'export.dart';
import 'models.dart';
import 'store.dart';
import 'widgets.dart';

enum _EntryAction { edit, time, copy, delete }

enum _ChatAction { rename, export, delete }

/// One log, shown as a conversation.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.store,
    required this.chatId,
    this.initialFilter = '',
  });

  final LogStore store;
  final int chatId;

  /// Opens with the entries already filtered to those containing this text.
  final String initialFilter;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final _input = TextEditingController(text: _store.drafts[widget.chatId]);
  late final _filter = TextEditingController(text: widget.initialFilter);
  late bool _filtering = widget.initialFilter.isNotEmpty;
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();

  /// Newest first; null until loaded.
  List<Entry>? _entries;
  int _loads = 0;

  /// When set, the next entry is logged at this time instead of now.
  DateTime? _at;
  bool _sending = false;

  LogStore get _store => widget.store;

  static bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.linux ||
    TargetPlatform.macOS ||
    TargetPlatform.windows => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _store.addListener(_load);
    _input.addListener(() => _store.drafts[widget.chatId] = _input.text);
    _load();
  }

  @override
  void dispose() {
    _store.removeListener(_load);
    _input.dispose();
    _filter.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final load = ++_loads;
    final entries = await _store.entries(
      chatId: widget.chatId,
      query: _filter.text.trim(),
    );
    if (mounted && load == _loads) setState(() => _entries = entries);
  }

  /// On desktop Enter sends and Shift+Enter adds a line.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!_isDesktop ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        _input.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    _sending = true;
    try {
      final sent = await attempt(
        context,
        () => _store.addEntry(widget.chatId, body, at: _at),
      );
      if (!sent || !mounted) return;
      _input.clear();
      setState(() => _at = null);
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _focus.requestFocus();
    } finally {
      _sending = false;
    }
  }

  Future<void> _pickTime() async {
    final at = await pickDateTime(context, _at ?? DateTime.now());
    if (!mounted) return;
    if (at != null) setState(() => _at = at);
    _focus.requestFocus();
  }

  void _closeFilter() {
    _filter.clear();
    setState(() => _filtering = false);
    _load();
  }

  Future<void> _entryMenu(Entry entry) async {
    final action = await showModalBottomSheet<_EntryAction>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        Widget item(_EntryAction action, IconData icon, String label) =>
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.pop(context, action),
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              item(_EntryAction.edit, Icons.edit_outlined, 'Edit text'),
              item(_EntryAction.time, Icons.schedule, 'Change time'),
              item(_EntryAction.copy, Icons.copy, 'Copy'),
              item(_EntryAction.delete, Icons.delete_outline, 'Delete'),
            ],
          ),
        );
      },
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _EntryAction.edit:
        final body = await showDialog<String>(
          context: context,
          builder: (_) => _EditEntryDialog(body: entry.body),
        );
        if (body == null || !mounted) return;
        await attempt(context, () => _store.updateEntry(entry.id, body: body));
      case _EntryAction.time:
        final at = await pickDateTime(context, entry.at);
        if (at == null || !mounted) return;
        await attempt(context, () => _store.updateEntry(entry.id, at: at));
      case _EntryAction.copy:
        await Clipboard.setData(ClipboardData(text: entry.body));
      case _EntryAction.delete:
        final messenger = ScaffoldMessenger.of(context);
        final deleted = await attempt(
          context,
          () => _store.deleteEntry(entry.id),
        );
        if (!deleted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Entry deleted'),
              persist: false,
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (_store.chat(entry.chatId) == null) return;
                  _store.addEntry(entry.chatId, entry.body, at: entry.at);
                },
              ),
            ),
          );
    }
  }

  void _rename(Chat chat) => Navigator.push(
    context,
    MaterialPageRoute<int>(
      builder: (_) => ChatEditor(store: _store, existing: chat),
    ),
  );

  Future<void> _delete(Chat chat) async {
    final n = chat.entryCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${chat.name}?'),
        content: Text(
          n == 0
              ? 'This log is empty.'
              : 'This permanently deletes ${_count(n)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (await attempt(context, () => _store.deleteChat(chat.id)) && mounted) {
      Navigator.pop(context);
    }
  }

  static String _count(int n) => n == 1 ? '1 entry' : '$n entries';

  @override
  Widget build(BuildContext context) {
    final chat = _store.chat(widget.chatId);
    // Deleted, here or by something else.
    if (chat == null) return Scaffold(appBar: AppBar());
    return PopScope(
      canPop: !_filtering,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeFilter();
      },
      child: Scaffold(
        appBar: _filtering ? _filterBar(chat) : _chatBar(chat),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _conversation(chat)),
              if (!_filtering) _composer(chat),
            ],
          ),
        ),
      ),
    );
  }

  AppBar _filterBar(Chat chat) => AppBar(
    leading: BackButton(onPressed: _closeFilter),
    title: TextField(
      controller: _filter,
      autofocus: widget.initialFilter.isEmpty,
      decoration: InputDecoration(
        hintText: 'Search ${chat.name}',
        border: InputBorder.none,
      ),
      onChanged: (_) => _load(),
    ),
  );

  AppBar _chatBar(Chat chat) => AppBar(
    titleSpacing: 0,
    title: InkWell(
      onTap: () => _rename(chat),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              chat.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              _count(chat.entryCount),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
    actions: [
      IconButton(
        tooltip: 'Search',
        onPressed: () => setState(() => _filtering = true),
        icon: const Icon(Icons.search),
      ),
      PopupMenuButton<_ChatAction>(
        onSelected: (action) => switch (action) {
          _ChatAction.rename => _rename(chat),
          _ChatAction.export => exportCsv(context, _store, chat: chat),
          _ChatAction.delete => _delete(chat),
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: _ChatAction.rename, child: Text('Rename log')),
          PopupMenuItem(value: _ChatAction.export, child: Text('Export CSV')),
          PopupMenuItem(value: _ChatAction.delete, child: Text('Delete log')),
        ],
      ),
    ],
  );

  Widget _conversation(Chat chat) {
    final entries = _entries;
    if (entries == null) return const SizedBox.shrink();
    if (entries.isEmpty) {
      return Center(
        child: Text(
          _filtering ? 'Nothing found' : 'Nothing logged yet',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final entry = entries[i];
        final startsDay =
            i == entries.length - 1 ||
            !DateUtils.isSameDay(entry.at, entries[i + 1].at);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (startsDay)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        dayLabel(entry.at),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                  ),
                ),
              ),
            _Bubble(entry: entry, onMenu: () => _entryMenu(entry)),
          ],
        );
      },
    );
  }

  Widget _composer(Chat chat) {
    final at = _at;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (at != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 4),
              child: InputChip(
                label: Text('${dayLabel(at)}, ${timeLabel(context, at)}'),
                onPressed: _pickTime,
                onDeleted: () => setState(() => _at = null),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Log for another time',
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule),
              ),
              Expanded(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  autofocus: _isDesktop,
                  minLines: 1,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Message ${chat.name}',
                    filled: true,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Send',
                onPressed: _send,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry, required this.onMenu});

  final Entry entry;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onColor = theme.colorScheme.onPrimaryContainer;
    return Padding(
      padding: const EdgeInsets.only(left: 48, bottom: 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            color: theme.colorScheme.primaryContainer,
            borderRadius: const BorderRadius.all(Radius.circular(18))
                .copyWith(bottomRight: const Radius.circular(4)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onLongPress: onMenu,
              onSecondaryTap: onMenu,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 10,
                  children: [
                    Text(
                      entry.body,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: onColor,
                      ),
                    ),
                    Text(
                      timeLabel(context, entry.at),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: onColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditEntryDialog extends StatefulWidget {
  const _EditEntryDialog({required this.body});

  final String body;

  @override
  State<_EditEntryDialog> createState() => _EditEntryDialogState();
}

class _EditEntryDialogState extends State<_EditEntryDialog> {
  late final _body = TextEditingController(text: widget.body);

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit entry'),
    content: TextField(
      controller: _body,
      autofocus: true,
      minLines: 1,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () {
          final body = _body.text.trim();
          if (body.isNotEmpty) Navigator.pop(context, body);
        },
        child: const Text('Save'),
      ),
    ],
  );
}
