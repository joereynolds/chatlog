import 'package:flutter/material.dart';

import 'models.dart';
import 'store.dart';
import 'widgets.dart';

/// Creates a chat, or renames [existing]. Pops with the chat's id when saved.
class ChatEditor extends StatefulWidget {
  const ChatEditor({super.key, required this.store, this.existing});

  final LogStore store;
  final Chat? existing;

  @override
  State<ChatEditor> createState() => _ChatEditorState();
}

class _ChatEditorState extends State<ChatEditor> {
  late final _name = TextEditingController(text: widget.existing?.name);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    _saving = true;
    var id = widget.existing?.id;
    final saved = await attempt(context, () async {
      if (id == null) {
        id = await widget.store.addChat(name);
      } else {
        await widget.store.renameChat(id!, name);
      }
    });
    _saving = false;
    if (saved && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.existing == null ? 'New log' : 'Rename log'),
      actions: [
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (context, value, _) => TextButton(
            onPressed: value.text.trim().isEmpty ? null : _save,
            child: const Text('Save'),
          ),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Name',
          hintText: 'Meditation, gym, bouldering…',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _save(),
      ),
    ),
  );
}
