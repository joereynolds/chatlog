import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'chat_screen.dart';
import 'models.dart';
import 'stats.dart';
import 'store.dart';
import 'widgets.dart';

const _emptyColor = Color(0xFF233138);
const _barColor = Color(0xFF00B896);

/// One per log, in this order: neighbours were checked to stay distinguishable
/// with colour blindness. Logs beyond these share [_otherColor].
const _logColors = [
  Color(0xFF338CED),
  Color(0xFFE76624),
  Color(0xFF00A888),
  Color(0xFFD28E05),
  Color(0xFFE24D8B),
  Color(0xFF0AAC23),
  Color(0xFF9887EF),
  Color(0xFFEB6263),
];
const _otherColor = Color(0xFF8696A0);

String _entryCount(int n) => n == 1 ? '1 entry' : '$n entries';

String _dayTitle(DateTime day) => DateFormat('EEE d MMM y').format(day);

/// Charts of what was logged when, for every log or just one.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.store});

  final LogStore store;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  /// Every entry, newest first; null until loaded.
  List<Entry>? _all;
  int _loads = 0;

  /// The log being shown, or null for all of them.
  int? _chatId;

  /// The month being shown, or null for the whole year.
  DateTime? _month;

  LogStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _store.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _store.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final load = ++_loads;
    final all = await _store.entries();
    if (!mounted || load != _loads) return;
    setState(() {
      _all = all;
      if (_chatId != null && _store.chat(_chatId!) == null) _chatId = null;
    });
  }

  Future<void> _showDay(
    DateTime day,
    List<Entry> entries,
    List<Chat> chats,
    Map<int, Color> colors,
  ) async {
    // The sheet answers with what to do once it has closed.
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _DaySheet(
        day: day,
        entries: entries,
        chats: chats,
        colors: colors,
        onOpen: (entry) => Navigator.pop(context, () => _open(entry)),
        onLog: (chat, body, at) =>
            Navigator.pop(context, () => _quickLog(chat, body, at)),
      ),
    );
    if (mounted) action?.call();
  }

  void _open(Entry entry) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ChatScreen(store: _store, chatId: entry.chatId),
    ),
  );

  Future<void> _quickLog(Chat chat, String body, DateTime at) async {
    final messenger = ScaffoldMessenger.of(context);
    // Outlives this screen, as the message with Undo does.
    final navigator = Navigator.of(context);
    late final int id;
    final logged = await attempt(
      context,
      () async => id = await _store.addEntry(chat.id, body, at: at),
    );
    if (!logged) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${chat.name} logged for ${_dayTitle(at)}'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                attempt(navigator.context, () => _store.deleteEntry(id)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: all == null
          ? const SizedBox.shrink()
          : _store.chats.isEmpty
          ? const Center(child: Text('Create a log first'))
          : _charts(all),
    );
  }

  Widget _charts(List<Entry> all) {
    final today = dayOf(DateTime.now());
    final tomorrow = addDays(today, 1);
    final entries = [
      for (final e in all)
        if ((_chatId == null || e.chatId == _chatId) && e.at.isBefore(tomorrow))
          e,
    ];
    final byDay = groupByDay(entries);
    // Colours go by who was logged to first, so filtering never repaints a log
    // and new ones come last.
    final ordered = [..._store.chats]
      ..sort((a, b) {
        final byFirst = (a.firstAt ?? a.usedAt).compareTo(
          b.firstAt ?? b.usedAt,
        );
        return byFirst != 0 ? byFirst : a.name.compareTo(b.name);
      });
    final colors = {
      for (final (i, chat) in ordered.indexed)
        chat.id: i < _logColors.length ? _logColors[i] : _otherColor,
    };
    final chats = [
      for (final chat in ordered)
        if (_chatId == null || chat.id == _chatId) chat,
    ];
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              _filter(),
              _CalendarCard(
                byDay: byDay,
                today: today,
                month: _month,
                onMonth: (month) => setState(() => _month = month),
                chats: chats,
                colors: colors,
                onDay: (day, entries) => _showDay(day, entries, chats, colors),
              ),
              _HoursCard(entries: entries),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filter() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      spacing: 8,
      children: [
        for (final (id, name) in [
          (null, 'All'),
          for (final chat in _store.chats) (chat.id, chat.name),
        ])
          ChoiceChip(
            label: Text(name),
            selected: id == _chatId,
            showCheckmark: false,
            onSelected: (_) => setState(() => _chatId = id),
          ),
      ],
    ),
  );
}

typedef _OnDay = void Function(DateTime day, List<Entry> entries);

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.subtitle,
    required this.children,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card.filled(
    color: const Color(0xFF111B21),
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

/// What was logged on a day, and a quick way to log something more.
class _DaySheet extends StatefulWidget {
  const _DaySheet({
    required this.day,
    required this.entries,
    required this.chats,
    required this.colors,
    required this.onOpen,
    required this.onLog,
  });

  final DateTime day;
  final List<Entry> entries;

  /// The logs to choose from.
  final List<Chat> chats;
  final Map<int, Color> colors;
  final void Function(Entry entry) onOpen;
  final void Function(Chat chat, String body, DateTime at) onLog;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  final _note = TextEditingController();
  TimeOfDay _time = TimeOfDay.now();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _time);
    if (time != null && mounted) setState(() => _time = time);
  }

  void _log(Chat chat) {
    final note = _note.text.trim();
    final day = widget.day;
    widget.onLog(
      chat,
      note.isEmpty ? 'Done' : note,
      DateTime(day.year, day.month, day.day, _time.hour, _time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    return Padding(
      // Stay above the keyboard.
      padding: MediaQuery.viewInsetsOf(context),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(
            title: Text(_dayTitle(widget.day)),
            subtitle: Text(
              entries.isEmpty ? 'Nothing logged' : _entryCount(entries.length),
            ),
          ),
          for (final entry in entries.reversed)
            ListTile(
              title: Text(_name(entry)),
              subtitle: Text(
                entry.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(timeLabel(context, entry.at)),
              onTap: () => widget.onOpen(entry),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    controller: _note,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Note (optional)',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule, size: 18),
                  label: Text(_time.format(context)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final chat in widget.chats)
                  ActionChip(
                    avatar: Center(child: _Swatch(widget.colors[chat.id]!)),
                    label: Text(chat.name),
                    tooltip: 'Log ${chat.name}',
                    onPressed: () => _log(chat),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _name(Entry entry) =>
      widget.chats.firstWhere((c) => c.id == entry.chatId).name;
}

/// A calendar coloured by log: the last twelve months, or one month with days
/// big enough to read and tap.
class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.byDay,
    required this.today,
    required this.month,
    required this.onMonth,
    required this.chats,
    required this.colors,
    required this.onDay,
  });

  final Map<DateTime, List<Entry>> byDay;
  final DateTime today;

  /// The first day of the month to show, or null for the year.
  final DateTime? month;
  final ValueChanged<DateTime?> onMonth;

  /// The logs being shown, oldest first.
  final List<Chat> chats;
  final Map<int, Color> colors;
  final _OnDay onDay;

  @override
  Widget build(BuildContext context) {
    final month = this.month;
    final thisMonth = DateTime(today.year, today.month);
    final first = month ?? DateTime(today.year, today.month - 11);
    final end = month == null
        ? addDays(today, 1)
        : DateTime(month.year, month.month + 1);
    final shown = byDay.entries.where(
      (e) => !e.key.isBefore(first) && e.key.isBefore(end),
    );
    final total = shown.fold(0, (sum, e) => sum + e.value.length);
    final streak = currentStreak(byDay, today);
    Widget cell(DateTime day) => _DayCell(
      day: day,
      entries: byDay[day] ?? const [],
      chats: chats,
      colors: colors,
      onDay: onDay,
      numbered: month != null,
      isToday: day == today,
    );
    return _Card(
      title: month == null ? 'Year' : DateFormat('MMMM y').format(month),
      subtitle:
          '${_entryCount(total)} on ${_days(shown.length)}'
          '${month == null ? ' · $streak-day streak' : ''}',
      trailing: month == null
          ? TextButton.icon(
              onPressed: () => onMonth(thisMonth),
              icon: const Icon(Icons.calendar_view_month, size: 18),
              label: const Text('Month'),
            )
          : TextButton.icon(
              onPressed: () => onMonth(null),
              icon: const Icon(Icons.calendar_month, size: 18),
              label: const Text('Year'),
            ),
      children: [
        if (month == null)
          _Months(today: today, cell: cell, onMonth: onMonth)
        else
          _Month(
            month: month,
            today: today,
            cell: cell,
            onPrevious: () => onMonth(DateTime(month.year, month.month - 1)),
            onNext: month.isBefore(thisMonth)
                ? () => onMonth(DateTime(month.year, month.month + 1))
                : null,
          ),
        const SizedBox(height: 16),
        _LogLegend(chats: chats, colors: colors),
      ],
    );
  }
}

/// One month, filling the width. Swipe or use the arrows for another.
class _Month extends StatelessWidget {
  const _Month({
    required this.month,
    required this.today,
    required this.cell,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final DateTime today;
  final Widget Function(DateTime day) cell;
  final VoidCallback onPrevious;

  /// Null if there is nothing later to show.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.labelMedium;
    final blanks = month.weekday - 1;
    final length = DateTime(month.year, month.month + 1, 0).day;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            final speed = details.primaryVelocity ?? 0;
            if (speed > 200) onPrevious();
            if (speed < -200) onNext?.call();
          },
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Tap a day to log', style: small),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: onNext,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  for (var d = 0; d < 7; d++)
                    Expanded(
                      child: Text(
                        DateFormat.E().format(addDays(month, d - blanks)),
                        textAlign: TextAlign.center,
                        style: small,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // Always six weeks, so the arrows and the rest stay put.
              for (var week = 0; week < 6; week++)
                Row(
                  children: [
                    for (
                      var d = week * 7 - blanks;
                      d < week * 7 - blanks + 7;
                      d++
                    )
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: d < 0 || d >= length
                              ? null
                              : addDays(month, d).isAfter(today)
                              ? Center(child: Text('${d + 1}', style: small))
                              : cell(addDays(month, d)),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A calendar for each of the last twelve months, built from [cell].
class _Months extends StatelessWidget {
  const _Months({
    required this.today,
    required this.cell,
    required this.onMonth,
  });

  final DateTime today;

  /// Called with the month whose name was tapped.
  final ValueChanged<DateTime> onMonth;
  final Widget Function(DateTime day) cell;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 16.0;
      final columns = constraints.maxWidth > 700 ? 6 : 3;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      // Round down, or seven cells can come out a hair wider than the month.
      final size = (width / 7 * 10).floor() / 10;
      return Wrap(
        spacing: gap,
        runSpacing: 4,
        children: [
          for (var i = 11; i >= 0; i--)
            SizedBox(
              width: width,
              child: _month(
                context,
                DateTime(today.year, today.month - i),
                size,
              ),
            ),
        ],
      );
    },
  );

  Widget _month(BuildContext context, DateTime first, double size) {
    final length = DateTime(first.year, first.month + 1, 0).day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => onMonth(first),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Text(
                  DateFormat('MMM').format(first),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        Wrap(
          children: [
            SizedBox(width: size * (first.weekday - 1)),
            for (var d = 0; d < length; d++)
              SizedBox.square(
                dimension: size,
                child: addDays(first, d).isAfter(today)
                    ? null
                    : cell(addDays(first, d)),
              ),
          ],
        ),
      ],
    );
  }
}

/// A day's square, shared equally between the logs used that day.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.entries,
    required this.chats,
    required this.colors,
    required this.onDay,
    required this.numbered,
    required this.isToday,
  });

  final DateTime day;
  final List<Entry> entries;
  final List<Chat> chats;
  final Map<int, Color> colors;
  final _OnDay onDay;

  /// Whether the square is big enough to show which day it is.
  final bool numbered;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final ids = {for (final entry in entries) entry.chatId};
    final used = [
      for (final chat in chats)
        if (ids.contains(chat.id)) chat,
    ];
    final names = used.isEmpty
        ? 'Nothing logged'
        : used.map((chat) => chat.name).join(', ');
    return Tooltip(
      message: '${_dayTitle(day)}\n$names',
      child: GestureDetector(
        // The gap is part of the target, as the cells are small.
        behavior: HitTestBehavior.opaque,
        onTap: () => onDay(day, entries),
        child: numbered ? _numbered(context, used) : _plain(used),
      ),
    );
  }

  Widget _plain(List<Chat> used) => Padding(
    padding: const EdgeInsets.all(1.5),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: used.isEmpty
          ? const ColoredBox(color: _emptyColor, child: SizedBox.expand())
          : _stripes(used),
    ),
  );

  /// The number gets a plain background, as it can't be read on every colour.
  Widget _numbered(BuildContext context, List<Chat> used) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(2),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _emptyColor,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: isToday
          ? BoxDecoration(
              border: Border.all(color: scheme.onSurface, width: 1.5),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: Text(
                '${day.day}',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: scheme.onSurface),
              ),
            ),
          ),
          if (used.isNotEmpty) Expanded(child: _stripes(used)),
        ],
      ),
    );
  }

  Widget _stripes(List<Chat> used) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 1,
    children: [
      for (final chat in used)
        Expanded(child: ColoredBox(color: colors[chat.id]!)),
    ],
  );
}

class _LogLegend extends StatelessWidget {
  const _LogLegend({required this.chats, required this.colors});

  final List<Chat> chats;
  final Map<int, Color> colors;

  @override
  Widget build(BuildContext context) {
    final own = chats.where((c) => colors[c.id] != _otherColor);
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final (color, name) in [
          for (final chat in own) (colors[chat.id]!, chat.name),
          if (own.length < chats.length) (_otherColor, 'Other'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              _Swatch(color),
              Flexible(
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

String _days(int n) => n == 1 ? '1 day' : '$n days';

class _Swatch extends StatelessWidget {
  const _Swatch(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 11,
    height: 11,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(3),
    ),
  );
}

/// When in the day things get logged.
class _HoursCard extends StatelessWidget {
  const _HoursCard({required this.entries});

  final List<Entry> entries;

  @override
  Widget build(BuildContext context) {
    String hour(int h) => '${'${h % 24}'.padLeft(2, '0')}:00';
    return _Card(
      title: 'Time of day',
      subtitle: 'Entries by hour, all time',
      children: [
        _Bars(
          bars: [
            for (final (h, n) in countByHour(entries).indexed)
              _Bar(n, '${hour(h)}–${hour(h + 1)}\n${_entryCount(n)}'),
          ],
          labels: [hour(0), hour(12), hour(23)],
        ),
      ],
    );
  }
}

class _Bar {
  const _Bar(this.value, this.tooltip);

  final int value;
  final String tooltip;
}

/// Bars on a shared axis, labelled at the first, middle and last bar.
class _Bars extends StatelessWidget {
  const _Bars({required this.bars, required this.labels});

  final List<_Bar> bars;
  final List<String> labels;

  static const _height = 140.0;
  static const _axisWidth = 28.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall!
        .copyWith(color: scheme.onSurfaceVariant);
    // An even top keeps the middle gridline on a whole number.
    final most = bars.map((b) => b.value).reduce(max);
    final top = max(4, most + most % 2);

    return Column(
      children: [
        SizedBox(
          height: _height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final value in [0, top ~/ 2, top])
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: _height * value / top - 8,
                  height: 16,
                  child: Row(
                    children: [
                      SizedBox(
                        width: _axisWidth,
                        child: Text('$value', style: style),
                      ),
                      Expanded(
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: scheme.outlineVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              Positioned.fill(
                left: _axisWidth,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final bar in bars) Expanded(child: _column(bar, top)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: _axisWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [for (final label in labels) Text(label, style: style)],
          ),
        ),
      ],
    );
  }

  Widget _column(_Bar bar, int top) => Tooltip(
    message: bar.tooltip,
    child: Container(
      // Transparent, so that the whole column responds and not just the bar.
      color: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 1),
      alignment: Alignment.bottomCenter,
      child: Container(
        height: _height * bar.value / top,
        constraints: const BoxConstraints(maxWidth: 22),
        decoration: BoxDecoration(
          color: _barColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        ),
      ),
    ),
  );
}
