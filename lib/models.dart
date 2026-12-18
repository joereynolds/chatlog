/// A kind of log ("Meditation", "Gym"), presented as someone you chat to.
class Chat {
  const Chat({
    required this.id,
    required this.name,
    this.lastBody,
    this.lastAt,
    this.entryCount = 0,
  });

  final int id;
  final String name;

  final String? lastBody;
  final DateTime? lastAt;
  final int entryCount;

  factory Chat.fromRow(Map<String, Object?> row) {
    final lastAt = row['last_at'] as int?;
    return Chat(
      id: row['id'] as int,
      name: row['name'] as String,
      lastBody: row['last_body'] as String?,
      lastAt: lastAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastAt),
      entryCount: row['entry_count'] as int,
    );
  }
}

/// One message sent to a [Chat].
class Entry {
  const Entry({
    required this.id,
    required this.chatId,
    required this.body,
    required this.at,
  });

  final int id;
  final int chatId;
  final String body;

  /// When the activity happened, which may be earlier than when it was typed.
  final DateTime at;

  factory Entry.fromRow(Map<String, Object?> row) => Entry(
    id: row['id'] as int,
    chatId: row['chat_id'] as int,
    body: row['body'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int),
  );
}
