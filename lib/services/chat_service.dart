import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';

typedef Snap = QuerySnapshot<Map<String, dynamic>>;

class ChatService {
  static final _db = FirebaseFirestore.instance;
  static String? _myName;

  static String get myId => FirebaseAuth.instance.currentUser!.uid;

  static DocumentReference<Map<String, dynamic>> get _me =>
      _db.collection('users').doc(myId);

  /// Logout par cache saaf karne ke liye.
  static void reset() => _myName = null;

  /// Dono users ke uid sort karke ek fixed chat id banta hai (1-to-1 chat).
  static String chatId(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  // ---------- Profile ----------

  /// Pehli baar login par user ka document banata hai. Naam wapas deta hai.
  static Future<String> ensureUser() async {
    final user = FirebaseAuth.instance.currentUser!;
    final ref = _db.collection('users').doc(user.uid);
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'username': (user.email ?? '').split('@').first,
        'name': '',
        'photo': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return '';
    }
    final name = (snap.data()?['name'] ?? '') as String;
    if (name.isNotEmpty) _myName = name;
    return name;
  }

  static Future<String> myName() async {
    if (_myName != null) return _myName!;
    final d = await _me.get();
    final u = d.data() ?? {};
    final n = (u['name'] ?? '') as String;
    final name = n.isNotEmpty ? n : ((u['username'] ?? '') as String);
    if (name.isNotEmpty) _myName = name;
    return name;
  }

  static Future<void> setName(String name) {
    _myName = name;
    return _me.update({'name': name});
  }

  /// DP: chhoti photo base64 text ban ke profile mein save hoti hai.
  static Future<void> setPhoto(String base64Photo) =>
      _me.update({'photo': base64Photo});

  static Stream<DocumentSnapshot<Map<String, dynamic>>> myProfile() =>
      _me.snapshots();

  static Stream<Snap> users() => _db.collection('users').snapshots();

  // ---------- Chats ----------

  static Stream<Snap> myChats() => _db
      .collection('chats')
      .where('members', arrayContains: myId)
      .snapshots();

  /// Aakhri 50 messages.
  static Stream<Snap> messages(String chatId) => _db
      .collection('chats')
      .doc(chatId)
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots();

  /// [members] sirf 1-to-1 chat ke liye bhejo (group ke liye khaali list).
  static Future<void> send(
    String chatId,
    List<String> members,
    bool isGroup,
    Map<String, dynamic> data,
    String preview,
  ) async {
    final name = await myName();
    final chat = _db.collection('chats').doc(chatId);
    await chat.collection('messages').add({
      ...data,
      'senderId': myId,
      'senderName': name,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await chat.set({
      if (!isGroup) 'members': members,
      'isGroup': isGroup,
      'lastMessage': preview,
      'lastTime': FieldValue.serverTimestamp(),
      'lastSender': myId,
    }, SetOptions(merge: true));
  }

  // ---------- Group ----------

  static Future<String> createGroup(String name, List<String> memberIds) async {
    final ref = await _db.collection('chats').add({
      'members': [myId, ...memberIds],
      'isGroup': true,
      'name': name,
      'createdBy': myId,
      'lastMessage': 'Group ban gaya',
      'lastTime': FieldValue.serverTimestamp(),
      'lastSender': myId,
    });
    return ref.id;
  }

  static Future<void> leaveGroup(String chatId) =>
      _db.collection('chats').doc(chatId).update({
        'members': FieldValue.arrayRemove([myId]),
      });

  static Future<List<Map<String, dynamic>>> groupMembers(String chatId) async {
    final c = await _db.collection('chats').doc(chatId).get();
    final ids = List<String>.from(c.data()?['members'] ?? []);
    final docs = await Future.wait(
        ids.map((id) => _db.collection('users').doc(id).get()));
    return docs.map((d) => <String, dynamic>{'id': d.id, ...?d.data()}).toList();
  }

  // ---------- Pin / Favourite / Lock / Clear (sirf apne liye) ----------

  static Stream<Snap> prefs() => _me.collection('prefs').snapshots();

  static Stream<DocumentSnapshot<Map<String, dynamic>>> pref(String chatId) =>
      _me.collection('prefs').doc(chatId).snapshots();

  static Future<void> setPref(String chatId, Map<String, dynamic> data) => _me
      .collection('prefs')
      .doc(chatId)
      .set(data, SetOptions(merge: true));

  // ---------- Block ----------

  static Stream<Snap> blocked() => _me.collection('blocked').snapshots();

  static Future<void> block(String uid) => _me
      .collection('blocked')
      .doc(uid)
      .set({'at': FieldValue.serverTimestamp()});

  static Future<void> unblock(String uid) =>
      _me.collection('blocked').doc(uid).delete();

  // ---------- Saved messages ----------

  static Stream<Snap> saved() =>
      _me.collection('saved').orderBy('savedAt', descending: true).snapshots();

  static Future<void> saveMessage(Map<String, dynamic> m, String chatTitle) =>
      _me.collection('saved').add({
        'type': m['type'] ?? 'text',
        'text': m['text'],
        'image': m['image'],
        'senderName': m['senderName'],
        'chatTitle': chatTitle,
        'savedAt': FieldValue.serverTimestamp(),
      });

  static Future<void> unsave(String id) =>
      _me.collection('saved').doc(id).delete();

  // ---------- Save chat / Clear chat / Delete chat (sirf apne liye) ----------

  /// Chat ke aakhri messages (text) ek saath Saved mein rakhta hai. Kitne save hue wo wapas deta hai.
  static Future<int> saveChat(
    String chatId,
    String chatTitle, {
    Set<String> blocked = const {},
    Timestamp? clearedAt,
  }) async {
    final s = await _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    final lines = <Map<String, dynamic>>[];
    for (final d in s.docs.reversed) {
      final m = d.data();
      if (blocked.contains(m['senderId'])) continue;
      final t = m['createdAt'] as Timestamp?;
      if (clearedAt != null && t != null && t.compareTo(clearedAt) <= 0) {
        continue;
      }
      var text =
          m['type'] == 'image' ? '📷 Photo' : ((m['text'] ?? '') as String);
      if (text.length > 500) text = text.substring(0, 500);
      lines.add({
        'from': m['senderId'] == myId ? 'Aap' : ((m['senderName'] ?? '') as String),
        'text': text,
        'at': t,
      });
    }
    if (lines.isEmpty) return 0;
    await _me.collection('saved').add({
      'type': 'chat',
      'chatTitle': chatTitle,
      'count': lines.length,
      'lines': lines,
      'savedAt': FieldValue.serverTimestamp(),
    });
    return lines.length;
  }

  static Future<void> clearChat(String chatId) =>
      setPref(chatId, {'clearedAt': Timestamp.now()});

  /// 1-to-1: chat list se hat jaati hai (naya message aane par wapas dikhti hai).
  /// Group: group chhod deta hai aur list se hat jaati hai.
  static Future<void> deleteChat(String chatId, bool isGroup) async {
    await setPref(chatId, {
      'deletedAt': Timestamp.now(),
      'clearedAt': Timestamp.now(),
      'pinned': false,
      'favourite': false,
    });
    if (isGroup) await leaveGroup(chatId);
  }

  // ---------- Chat lock PIN ----------

  static String _hash(String pin) =>
      sha256.convert(utf8.encode('$myId:$pin')).toString();

  static DocumentReference<Map<String, dynamic>> get _pinDoc =>
      _me.collection('private').doc('settings');

  static Future<bool> hasPin() async {
    final d = await _pinDoc.get();
    return ((d.data()?['pin'] ?? '') as String).isNotEmpty;
  }

  static Future<void> setPin(String pin) =>
      _pinDoc.set({'pin': _hash(pin)}, SetOptions(merge: true));

  static Future<bool> checkPin(String pin) async {
    final d = await _pinDoc.get();
    return d.data()?['pin'] == _hash(pin);
  }
}
