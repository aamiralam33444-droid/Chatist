import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/chat_service.dart';

/// Call lagana/uthana Firestore ke through hota hai (signaling).
/// Asli audio/video Agora ke servers se jaata hai.
class CallService {
  static final _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _calls =>
      _db.collection('calls');

  /// Channel ka naam call ki id hi rakhte hain, to dono taraf wahi channel join hota hai.
  static Future<String> startCall({
    required String otherId,
    required String otherName,
    String? otherPhoto,
    required bool isVideo,
  }) async {
    final myName = await ChatService.myName();
    final ref = await _calls.add({
      'callerId': ChatService.myId,
      'callerName': myName,
      'calleeId': otherId,
      'calleeName': otherName,
      'calleePhoto': otherPhoto,
      'isVideo': isVideo,
      'status': 'ringing',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> call(String callId) =>
      _calls.doc(callId).snapshots();

  /// Jab app khula ho, naye aane wale calls (sirf ringing wale, sabse naya).
  static Stream<QuerySnapshot<Map<String, dynamic>>> incoming() => _calls
      .where('calleeId', isEqualTo: ChatService.myId)
      .where('status', isEqualTo: 'ringing')
      .orderBy('createdAt', descending: true)
      .limit(1)
      .snapshots();

  static Future<void> accept(String callId) =>
      _calls.doc(callId).update({'status': 'accepted'});

  static Future<void> reject(String callId) =>
      _calls.doc(callId).update({'status': 'rejected'});

  static Future<void> cancel(String callId) =>
      _calls.doc(callId).update({'status': 'cancelled'});

  static Future<void> end(String callId) =>
      _calls.doc(callId).update({'status': 'ended'});
}
