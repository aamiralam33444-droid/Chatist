import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
import 'settings_screen.dart';

class _ChatItem {
  final String id;
  final String title;
  final String? photo;
  final String? otherId;
  final bool isGroup;
  final String lastMessage;
  final DateTime time;
  final bool pinned;
  final bool fav;
  final bool locked;
  final bool blocked;
  const _ChatItem({
    required this.id,
    required this.title,
    required this.photo,
    required this.otherId,
    required this.isGroup,
    required this.lastMessage,
    required this.time,
    required this.pinned,
    required this.fav,
    required this.locked,
    required this.blocked,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  bool _searching = false;
  String _query = '';
  final _searchCtrl = TextEditingController();

  Map<String, Map<String, dynamic>> _users = {};
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _chats = [];
  Map<String, Map<String, dynamic>> _prefs = {};
  Set<String> _blocked = {};
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _subs.add(ChatService.users().listen((s) {
      if (mounted) {
        setState(() => _users = {for (final d in s.docs) d.id: d.data()});
      }
    }, onError: (_) {}));
    _subs.add(ChatService.myChats().listen((s) {
      if (mounted) setState(() => _chats = s.docs);
    }, onError: (_) {}));
    _subs.add(ChatService.prefs().listen((s) {
      if (mounted) {
        setState(() => _prefs = {for (final d in s.docs) d.id: d.data()});
      }
    }, onError: (_) {}));
    _subs.add(ChatService.blocked().listen((s) {
      if (mounted) setState(() => _blocked = s.docs.map((d) => d.id).toSet());
    }, onError: (_) {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final name = await ChatService.ensureUser();
    if (name.isEmpty && mounted) _askName();
  }

  Future<void> _askName() async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Aapka naam'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Naam likho'),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              final n = ctrl.text.trim();
              if (n.isEmpty) return;
              await ChatService.setName(n);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  String _nameOf(String uid) {
    final u = _users[uid];
    if (u == null) return 'User';
    final n = (u['name'] ?? '') as String;
    if (n.isNotEmpty) return n;
    final un = (u['username'] ?? u['phone'] ?? '') as String;
    return un.isEmpty ? 'User' : un;
  }

  List<_ChatItem> _items() {
    final me = ChatService.myId;
    final out = <_ChatItem>[];
    for (final d in _chats) {
      final c = d.data();
      final members = List<String>.from(c['members'] ?? []);
      final isGroup = c['isGroup'] == true;
      String title;
      String? photo;
      String? other;
      if (isGroup) {
        title = (c['name'] ?? 'Group') as String;
      } else {
        other = members.firstWhere((m) => m != me, orElse: () => me);
        title = _nameOf(other);
        photo = _users[other]?['photo'] as String?;
      }
      final p = _prefs[d.id] ?? {};
      final ts = c['lastTime'] as Timestamp?;
      final deletedAt = p['deletedAt'] as Timestamp?;
      if (deletedAt != null && ts != null && ts.compareTo(deletedAt) <= 0) {
        continue;
      }
      final clearedAt = p['clearedAt'] as Timestamp?;
      final cleared =
          clearedAt != null && ts != null && ts.compareTo(clearedAt) <= 0;
      out.add(_ChatItem(
        id: d.id,
        title: title,
        photo: photo,
        otherId: other,
        isGroup: isGroup,
        lastMessage: cleared ? '' : (c['lastMessage'] ?? '') as String,
        time: ts?.toDate() ?? DateTime.now(),
        pinned: p['pinned'] == true,
        fav: p['favourite'] == true,
        locked: p['locked'] == true,
        blocked: other != null && _blocked.contains(other),
      ));
    }
    out.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.time.compareTo(a.time);
    });
    return out;
  }

  String _timeText(DateTime t) {
    final now = DateTime.now();
    if (t.year == now.year && t.month == now.month && t.day == now.day) {
      return TimeOfDay.fromDateTime(t).format(context);
    }
    return '${t.day}/${t.month}';
  }

  Future<void> _open(_ChatItem it) async {
    if (it.locked) {
      final ok = await verifyPin(context, title: 'Locked chat: PIN daalo');
      if (!ok || !mounted) return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          chatId: it.id,
          title: it.title,
          otherId: it.otherId,
          isGroup: it.isGroup,
          photo: it.photo,
        ),
      ),
    );
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Sheet band karke kaam chalata hai aur error aaye to dikhata hai.
  Future<void> _run(
      BuildContext sheet, Future<void> Function() job, String done) async {
    Navigator.pop(sheet);
    try {
      await job();
      _toast(done);
    } catch (e) {
      _toast('Error: $e');
    }
  }

  /// Chat pe long press karne par ye menu khulta hai.
  Future<void> _chatMenu(_ChatItem it) async {
    if (it.locked) {
      final ok = await verifyPin(context, title: 'Locked chat: PIN daalo');
      if (!ok || !mounted) return;
    }
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                    it.pinned ? Icons.push_pin : Icons.push_pin_outlined),
                title: Text(it.pinned ? 'Unpin karo' : 'Pin karo'),
                onTap: () => _run(
                    sheet,
                    () => ChatService.setPref(it.id, {'pinned': !it.pinned}),
                    it.pinned ? 'Pin hata diya' : 'Chat pin ho gayi'),
              ),
              ListTile(
                leading: Icon(it.fav ? Icons.star : Icons.star_border),
                title: Text(it.fav ? 'Favourite se hatao' : 'Favourite karo'),
                onTap: () => _run(
                    sheet,
                    () => ChatService.setPref(it.id, {'favourite': !it.fav}),
                    it.fav
                        ? 'Favourite se hata diya'
                        : 'Favourite mein add ho gayi'),
              ),
              ListTile(
                leading: Icon(it.locked ? Icons.lock_open : Icons.lock_outline),
                title: Text(it.locked ? 'Unlock karo' : 'Lock karo'),
                onTap: () async {
                  Navigator.pop(sheet);
                  try {
                    if (it.locked) {
                      await ChatService.setPref(it.id, {'locked': false});
                      _toast('Chat unlock ho gayi');
                    } else if (await ensurePinSet(context)) {
                      await ChatService.setPref(it.id, {'locked': true});
                      _toast('Chat lock ho gayi');
                    }
                  } catch (e) {
                    _toast('Error: $e');
                  }
                },
              ),
              if (!it.isGroup && it.otherId != null)
                ListTile(
                  leading: Icon(
                      it.blocked ? Icons.check_circle_outline : Icons.block),
                  title: Text(it.blocked ? 'Unblock karo' : 'Block karo'),
                  onTap: () => _run(
                      sheet,
                      () => it.blocked
                          ? ChatService.unblock(it.otherId!)
                          : ChatService.block(it.otherId!),
                      it.blocked ? 'Unblock ho gaya' : 'Block ho gaya'),
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.bookmark_add_outlined),
                title: const Text('Save chat'),
                onTap: () async {
                  Navigator.pop(sheet);
                  try {
                    final n = await ChatService.saveChat(
                      it.id,
                      it.title,
                      blocked: _blocked,
                      clearedAt: _prefs[it.id]?['clearedAt'] as Timestamp?,
                    );
                    _toast(n == 0
                        ? 'Save karne ke liye koi message nahi'
                        : 'Chat Saved mein add ho gayi ($n messages)');
                  } catch (e) {
                    _toast('Error: $e');
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: const Text('Clear chat'),
                onTap: () async {
                  Navigator.pop(sheet);
                  final yes = await confirmDialog(context, 'Chat clear karo?',
                      'Saare messages sirf aapke liye hat jaayenge.');
                  if (!yes) return;
                  try {
                    await ChatService.clearChat(it.id);
                    _toast('Chat clear ho gayi');
                  } catch (e) {
                    _toast('Error: $e');
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title:
                    const Text('Delete', style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.pop(sheet);
                  final yes = await confirmDialog(
                      context,
                      'Chat delete karo?',
                      it.isGroup
                          ? 'Aap group chhod doge aur chat list se hat jaayegi.'
                          : 'Chat aapki list se hat jaayegi. Naya message aane par wapas dikhegi.');
                  if (!yes) return;
                  try {
                    await ChatService.deleteChat(it.id, it.isGroup);
                    _toast('Chat delete ho gayi');
                  } catch (e) {
                    _toast('Error: $e');
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(_ChatItem it) {
    final subtitle = it.locked
        ? '🔒 Locked chat'
        : (it.blocked ? 'Blocked' : it.lastMessage);
    return ListTile(
      leading: Avatar(photo: it.photo, name: it.title, isGroup: it.isGroup),
      title: Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_timeText(it.time), style: const TextStyle(fontSize: 12)),
          if (it.pinned || it.fav)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (it.pinned) const Icon(Icons.push_pin, size: 16),
                if (it.fav)
                  const Icon(Icons.star, size: 16, color: Colors.amber),
              ],
            ),
        ],
      ),
      onTap: () => _open(it),
      onLongPress: () => _chatMenu(it),
    );
  }

  Widget _chatList(List<_ChatItem> items, String emptyText) {
    if (items.isEmpty) return EmptyNote(emptyText);
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) => _tile(items[i]),
    );
  }

  Widget _savedTab() {
    return StreamBuilder<Snap>(
      stream: ChatService.saved(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final q = _query.trim().toLowerCase();
        final docs = snap.data!.docs.where((d) {
          if (q.isEmpty) return true;
          final m = d.data();
          return ((m['text'] ?? '') as String).toLowerCase().contains(q) ||
              ((m['chatTitle'] ?? '') as String).toLowerCase().contains(q);
        }).toList();
        if (docs.isEmpty) {
          return const EmptyNote(
              'Koi saved message nahi.\nChat mein message ko dabake rakho aur "Save karo" chuno.');
        }
        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, i) {
            final m = docs[i].data();
            final isImage = m['type'] == 'image';
            final from = ((m['senderName'] ?? '') as String);
            final chat = ((m['chatTitle'] ?? '') as String);
            if (m['type'] == 'chat') {
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.forum_outlined),
                  title: Text(chat),
                  subtitle: Text('Saved chat  •  ${m['count'] ?? 0} messages'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => _SavedChatScreen(m)),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => ChatService.unsave(docs[i].id),
                  ),
                ),
              );
            }
            return Card(
              child: ListTile(
                title: Text(from.isEmpty ? chat : '$from  •  $chat',
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: isImage
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Base64Image(
                              b64: (m['image'] ?? '') as String, width: 200),
                        )
                      : Text((m['text'] ?? '') as String,
                          style: const TextStyle(
                              fontSize: 16, color: Colors.black87)),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => ChatService.unsave(docs[i].id),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    var items = _items();
    if (q.isNotEmpty) {
      items = items.where((i) => i.title.toLowerCase().contains(q)).toList();
    }

    Widget body;
    if (_tab == 0) {
      body = _chatList(items,
          'Abhi koi chat nahi.\nNeeche + dabake nayi chat shuru karo.');
    } else if (_tab == 1) {
      body = _savedTab();
    } else {
      body = _chatList(items.where((i) => i.fav).toList(),
          'Koi favourite chat nahi.\nChat ke 3 dot menu se Favourite chuno.');
    }

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Search...', border: InputBorder.none),
                onChanged: (v) => setState(() => _query = v),
              )
            : const Text('Chatist'),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
              _searchCtrl.clear();
            }),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: body,
      floatingActionButton: _tab == 0
          ? FloatingActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NewChatScreen()),
              ),
              child: const Icon(Icons.chat),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Recent',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.star_border),
            selectedIcon: Icon(Icons.star),
            label: 'Favourite',
          ),
        ],
      ),
    );
  }
}

/// Save ki hui poori chat padhne ki screen.
class _SavedChatScreen extends StatelessWidget {
  final Map<String, dynamic> data;
  const _SavedChatScreen(this.data);

  @override
  Widget build(BuildContext context) {
    final lines = ((data['lines'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(title: Text((data['chatTitle'] ?? '') as String)),
      body: ListView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: lines.length,
        itemBuilder: (context, i) {
          final l = lines[i];
          final ts = l['at'] as Timestamp?;
          final when = ts == null
              ? ''
              : '${ts.toDate().day}/${ts.toDate().month}  ${TimeOfDay.fromDateTime(ts.toDate()).format(context)}';
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((l['from'] ?? '') as String,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF128C7E))),
                Text((l['text'] ?? '') as String,
                    style: const TextStyle(fontSize: 16)),
                Text(when,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.black54)),
              ],
            ),
          );
        },
      ),
    );
  }
}
