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

  Future<void> _showDay(DateTime day, List<Entry> entries) async {
    final entry = await showModalBottomSheet<Entry>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(_dayTitle(day)),
              subtitle: Text(
                entries.isEmpty
                    ? 'Nothing logged'
                    : _entryCount(entries.length),
              ),
            ),
            for (final entry in entries.reversed)
              ListTile(
                title: Text(_store.chat(entry.chatId)?.name ?? ''),
                subtitle: Text(
                  entry.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(timeLabel(context, entry.at)),
                onTap: () => Navigator.pop(context, entry),
              ),
          ],
        ),
      ),
    );
    if (entry == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(store: _store, chatId: entry.chatId),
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
          : all.isEmpty
          ? const Center(child: Text('Nothing logged yet'))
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
    // Colours follow creation order, so filtering never repaints a log.
    final ordered = [..._store.chats]..sort((a, b) => a.id.compareTo(b.id));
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
              _YearCard(
                byDay: byDay,
                today: today,
                chats: chats,
                colors: colors,
                onDay: _showDay,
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
  });

  final String title;
  final String subtitle;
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
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

/// The last twelve months as little calendars, coloured by log.
class _YearCard extends StatelessWidget {
  const _YearCard({
    required this.byDay,
    required this.today,
    required this.chats,
    required this.colors,
    required this.onDay,
  });

  final Map<DateTime, List<Entry>> byDay;
  final DateTime today;

  /// The logs being shown, oldest first.
  final List<Chat> chats;
  final Map<int, Color> colors;
  final _OnDay onDay;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(today.year, today.month - 11);
    final shown = byDay.entries.where((e) => !e.key.isBefore(first));
    final total = shown.fold(0, (sum, e) => sum + e.value.length);
    final streak = currentStreak(byDay, today);
    return _Card(
      title: 'Year',
      subtitle:
          '${_entryCount(total)} on ${_days(shown.length)} · '
          'current streak ${_days(streak)}',
      children: [
        _Months(
          today: today,
          cell: (day) => _DayCell(
            day: day,
            entries: byDay[day] ?? const [],
            chats: chats,
            colors: colors,
            onDay: onDay,
          ),
        ),
        const SizedBox(height: 16),
        _LogLegend(chats: chats, colors: colors),
      ],
    );
  }
}

/// A calendar for each of the last twelve months, built from [cell].
class _Months extends StatelessWidget {
  const _Months({required this.today, required this.cell});

  final DateTime today;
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
        runSpacing: 12,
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
      spacing: 4,
      children: [
        Text(
          DateFormat('MMM').format(first),
          style: Theme.of(context).textTheme.labelMedium,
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
  });

  final DateTime day;
  final List<Entry> entries;
  final List<Chat> chats;
  final Map<int, Color> colors;
  final _OnDay onDay;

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
        child: Padding(
          padding: const EdgeInsets.all(1.5),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 1,
              children: [
                if (used.isEmpty)
                  const Expanded(child: ColoredBox(color: _emptyColor)),
                for (final chat in used)
                  Expanded(child: ColoredBox(color: colors[chat.id]!)),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
