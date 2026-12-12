import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';

String _displayName(Map<String, dynamic> u) {
  final n = (u['name'] ?? '') as String;
  if (n.isNotEmpty) return n;
  return (u['username'] ?? u['phone'] ?? 'User') as String;
}

/// Nayi chat shuru karne ke liye users ki list.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nayi chat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF128C7E),
              child: Icon(Icons.group_add, color: Colors.white),
            ),
            title: const Text('Naya group'),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CreateGroupScreen())),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<Snap>(
              stream: ChatService.users(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final me = ChatService.myId;
                final docs = snap.data!.docs.where((d) {
                  if (d.id == me) return false;
                  if (_q.isEmpty) return true;
                  final u = d.data();
                  return _displayName(u).toLowerCase().contains(_q) ||
                      ((u['username'] ?? '') as String)
                          .toLowerCase()
                          .contains(_q);
                }).toList();
                if (docs.isEmpty) {
                  return const EmptyNote('Koi user nahi mila.');
                }
                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final u = docs[i].data();
                    final name = _displayName(u);
                    final un = (u['username'] ?? u['phone'] ?? '') as String;
                    final photo = u['photo'] as String?;
                    return ListTile(
                      leading: Avatar(photo: photo, name: name),
                      title: Text(name),
                      subtitle: Text(un.startsWith('+') ? un : '@$un'),
                      onTap: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            chatId: ChatService.chatId(me, docs[i].id),
                            title: name,
                            otherId: docs[i].id,
                            photo: photo,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Group banane ki screen: naam likho aur members chuno.
class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _name = TextEditingController();
  final Set<String> _selected = {};
  bool _busy = false;

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _msg('Group ka naam likho');
      return;
    }
    if (_selected.isEmpty) {
      _msg('Kam se kam ek member chuno');
      return;
    }
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    try {
      final id = await ChatService.createGroup(name, _selected.toList());
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(
        builder: (_) => ChatScreen(chatId: id, title: name, isGroup: true),
      ));
    } catch (e) {
      _msg('Error: $e');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Naya group')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _name,
              maxLength: 30,
              decoration: const InputDecoration(
                labelText: 'Group ka naam',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<Snap>(
              stream: ChatService.users(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final me = ChatService.myId;
                final docs = snap.data!.docs.where((d) => d.id != me).toList();
                if (docs.isEmpty) {
                  return const EmptyNote('Abhi koi aur user nahi hai.');
                }
                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final u = docs[i].data();
                    final name = _displayName(u);
                    final id = docs[i].id;
                    return CheckboxListTile(
                      value: _selected.contains(id),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _selected.add(id);
                        } else {
                          _selected.remove(id);
                        }
                      }),
                      secondary:
                          Avatar(photo: u['photo'] as String?, name: name),
                      title: Text(name),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _create,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text('Group banao (${_selected.length})'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
