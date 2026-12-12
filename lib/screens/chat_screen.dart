import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../call/call_screen.dart';
import '../call/call_service.dart';
import '../services/chat_service.dart';
import '../widgets/common.dart';
import 'new_chat_screen.dart';

class ChatScreen extends StatefulWidget {
  final String chatId;
  final String title;
  final String? otherId; // 1-to-1 chat mein samne wale ka id
  final bool isGroup;
  final String? photo;
  const ChatScreen({
    super.key,
    required this.chatId,
    required this.title,
    this.otherId,
    this.isGroup = false,
    this.photo,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();
  bool _sending = false;
  Map<String, dynamic> _pref = {};
  Set<String> _blocked = {};
  final List<StreamSubscription> _subs = [];

  bool get _pinned => _pref['pinned'] == true;
  bool get _fav => _pref['favourite'] == true;
  bool get _locked => _pref['locked'] == true;
  bool get _iBlocked =>
      widget.otherId != null && _blocked.contains(widget.otherId);
  List<String> get _members =>
      widget.isGroup ? <String>[] : [ChatService.myId, widget.otherId!];

  @override
  void initState() {
    super.initState();
    _subs.add(ChatService.pref(widget.chatId).listen((d) {
      if (mounted) setState(() => _pref = d.data() ?? {});
    }, onError: (_) {}));
    _subs.add(ChatService.blocked().listen((s) {
      if (mounted) setState(() => _blocked = s.docs.map((d) => d.id).toSet());
    }, onError: (_) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _text.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendText() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    try {
      await ChatService.send(widget.chatId, _members, widget.isGroup,
          {'type': 'text', 'text': t}, t.length > 60 ? t.substring(0, 60) : t);
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _sendPhoto() async {
    try {
      final XFile? f = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 50,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final b64 = base64Encode(bytes);
      // Firestore ke ek message ki limit 1MB hai.
      if (b64.length > 900000) {
        _msg('Photo bahut badi hai, koi chhoti photo chuno');
        return;
      }
      setState(() => _sending = true);
      await ChatService.send(widget.chatId, _members, widget.isGroup,
          {'type': 'image', 'image': b64}, '📷 Photo');
    } catch (e) {
      _msg('Error: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _onMenu(String v) async {
    try {
      switch (v) {
        case 'pin':
          final wasPinned = _pinned;
          await ChatService.setPref(widget.chatId, {'pinned': !wasPinned});
          _msg(wasPinned ? 'Pin hata diya' : 'Chat pin ho gayi');
          break;
        case 'fav':
          final wasFav = _fav;
          await ChatService.setPref(widget.chatId, {'favourite': !wasFav});
          _msg(wasFav ? 'Favourite se hata diya' : 'Favourite mein add ho gayi');
          break;
        case 'lock':
          await _toggleLock();
          break;
        case 'block':
          if (_iBlocked) {
            await ChatService.unblock(widget.otherId!);
            _msg('Unblock ho gaya');
          } else {
            await ChatService.block(widget.otherId!);
            _msg('Block ho gaya');
          }
          break;
        case 'save':
          final n = await ChatService.saveChat(
            widget.chatId,
            widget.title,
            blocked: _blocked,
            clearedAt: _pref['clearedAt'] as Timestamp?,
          );
          _msg(n == 0
              ? 'Save karne ke liye koi message nahi'
              : 'Chat Saved mein add ho gayi ($n messages)');
          break;
        case 'clear':
          if (await confirmDialog(context, 'Chat clear karo?',
              'Saare messages sirf aapke liye hat jaayenge.')) {
            await ChatService.clearChat(widget.chatId);
            _msg('Chat clear ho gayi');
          }
          break;
        case 'delete':
          if (await confirmDialog(
              context,
              'Chat delete karo?',
              widget.isGroup
                  ? 'Aap group chhod doge aur chat list se hat jaayegi.'
                  : 'Chat aapki list se hat jaayegi. Naya message aane par wapas dikhegi.')) {
            await ChatService.deleteChat(widget.chatId, widget.isGroup);
            if (mounted) Navigator.pop(context);
          }
          break;
        case 'group':
          if (mounted) {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CreateGroupScreen()));
          }
          break;
        case 'members':
          _showMembers();
          break;
        case 'leave':
          await ChatService.leaveGroup(widget.chatId);
          if (mounted) Navigator.pop(context);
          break;
      }
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _toggleLock() async {
    if (_locked) {
      final ok = await verifyPin(context, title: 'Unlock ke liye PIN');
      if (ok) {
        await ChatService.setPref(widget.chatId, {'locked': false});
        _msg('Chat unlock ho gayi');
      }
    } else {
      final ok = await ensurePinSet(context);
      if (ok) {
        await ChatService.setPref(widget.chatId, {'locked': true});
        _msg('Chat lock ho gayi');
      }
    }
  }

  void _showMembers() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Group members'),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: ChatService.groupMembers(widget.chatId),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const SizedBox(
                    height: 80,
                    child: Center(child: CircularProgressIndicator()));
              }
              return ListView(
                shrinkWrap: true,
                children: snap.data!.map((u) {
                  final n = (u['name'] ?? '') as String;
                  final un = (u['username'] ?? '') as String;
                  final title = n.isNotEmpty ? n : un;
                  return ListTile(
                    leading: Avatar(
                        photo: u['photo'] as String?,
                        name: title,
                        radius: 18),
                    title: Text(title),
                    subtitle: un.isEmpty ? null : Text('@$un'),
                  );
                }).toList(),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Band')),
        ],
      ),
    );
  }

  Future<void> _startCall(bool isVideo) async {
    if (widget.otherId == null) return;
    try {
      final callId = await CallService.startCall(
        otherId: widget.otherId!,
        otherName: widget.title,
        otherPhoto: widget.photo,
        isVideo: isVideo,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CallScreen(
            callId: callId,
            otherName: widget.title,
            otherPhoto: widget.photo,
            isVideo: isVideo,
            isCaller: true,
          ),
        ),
      );
    } catch (e) {
      _msg('Call error: $e');
    }
  }

  void _msgMenu(Map<String, dynamic> m) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.bookmark_add),
            title: const Text('Save karo'),
            onTap: () async {
              Navigator.pop(ctx);
              try {
                await ChatService.saveMessage(m, widget.title);
                _msg('Saved mein add ho gaya');
              } catch (e) {
                _msg('Error: $e');
              }
            },
          ),
          if ((m['type'] ?? 'text') == 'text')
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('Copy'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(
                    ClipboardData(text: (m['text'] ?? '') as String));
                _msg('Copy ho gaya');
              },
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cleared = _pref['clearedAt'] as Timestamp?;
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Avatar(
                photo: widget.photo,
                name: widget.title,
                isGroup: widget.isGroup,
                radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(widget.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          if (!widget.isGroup && widget.otherId != null && !_iBlocked) ...[
            IconButton(
              icon: const Icon(Icons.call),
              onPressed: () => _startCall(false),
            ),
            IconButton(
              icon: const Icon(Icons.videocam),
              onPressed: () => _startCall(true),
            ),
          ],
          PopupMenuButton<String>(
            onSelected: _onMenu,
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'pin',
                  child: Text(_pinned ? 'Unpin karo' : '📌 Pin karo')),
              PopupMenuItem(
                  value: 'fav',
                  child:
                      Text(_fav ? 'Favourite se hatao' : '⭐ Favourite karo')),
              PopupMenuItem(
                  value: 'lock',
                  child: Text(_locked ? 'Chat unlock karo' : '🔒 Chat lock karo')),
              if (!widget.isGroup)
                PopupMenuItem(
                    value: 'block',
                    child: Text(_iBlocked ? 'Unblock karo' : '🚫 Block karo')),
              const PopupMenuItem(value: 'save', child: Text('💾 Save chat')),
              const PopupMenuItem(value: 'clear', child: Text('Clear chat')),
              const PopupMenuItem(
                  value: 'delete',
                  child: Text('🗑️ Delete', style: TextStyle(color: Colors.red))),
              const PopupMenuItem(
                  value: 'group', child: Text('👥 Naya group banao')),
              if (widget.isGroup)
                const PopupMenuItem(value: 'members', child: Text('Members')),
              if (widget.isGroup)
                const PopupMenuItem(
                    value: 'leave', child: Text('Group chhodo')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<Snap>(
              stream: ChatService.messages(widget.chatId),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snap.data!.docs.where((d) {
                  final m = d.data();
                  if (_blocked.contains(m['senderId'])) return false;
                  final t = m['createdAt'] as Timestamp?;
                  if (cleared != null && t != null && t.compareTo(cleared) <= 0) {
                    return false;
                  }
                  return true;
                }).toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(8),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final m = docs[i].data();
                    final mine = m['senderId'] == ChatService.myId;
                    return MessageBubble(
                      key: ValueKey(docs[i].id),
                      data: m,
                      mine: mine,
                      showName: widget.isGroup && !mine,
                      onLongPress: () => _msgMenu(m),
                    );
                  },
                );
              },
            ),
          ),
          if (_sending) const LinearProgressIndicator(),
          if (_iBlocked)
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    const Expanded(
                        child: Text('Aapne is user ko block kiya hai')),
                    TextButton(
                      onPressed: () => ChatService.unblock(widget.otherId!),
                      child: const Text('Unblock'),
                    ),
                  ],
                ),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.photo),
                      onPressed: _sending ? null : _sendPhoto,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Message',
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    CircleAvatar(
                      backgroundColor: const Color(0xFF128C7E),
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Colors.white),
                        onPressed: _sendText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool mine;
  final bool showName;
  final VoidCallback? onLongPress;
  const MessageBubble({
    super.key,
    required this.data,
    required this.mine,
    this.showName = false,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final type = data['type'] ?? 'text';
    final ts = data['createdAt'] as Timestamp?;
    final time =
        ts == null ? '' : TimeOfDay.fromDateTime(ts.toDate()).format(context);
    final sender = (data['senderName'] ?? '') as String;

    Widget content;
    if (type == 'image') {
      content = Base64Image(b64: (data['image'] ?? '') as String);
    } else {
      content = Text(data['text'] ?? '', style: const TextStyle(fontSize: 16));
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.8),
          decoration: BoxDecoration(
            color: mine ? const Color(0xFFDCF8C6) : Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showName && sender.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(sender,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF128C7E))),
                ),
              content,
              const SizedBox(height: 2),
              Text(time,
                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}
