/// A kind of log ("Meditation", "Gym"), presented as someone you chat to.
class Chat {
  const Chat({
    required this.id,
    required this.name,
    required this.usedAt,
    this.firstAt,
    this.lastBody,
    this.lastAt,
    this.entryCount = 0,
  });

  /// Only meaningful while the app is running.
  final int id;
  final String name;

  /// When it was last logged to, or created if it is empty.
  final DateTime usedAt;

  final DateTime? firstAt;
  final String? lastBody;
  final DateTime? lastAt;
  final int entryCount;
}

/// One message sent to a [Chat].
class Entry {
  const Entry({
    required this.id,
    required this.chatId,
    required this.body,
    required this.at,
  });

  /// Only meaningful while the app is running.
  final int id;
  final int chatId;
  final String body;

  /// When the activity happened, to the minute. It may be earlier than when it
  /// was typed.
  final DateTime at;
}
