import 'package:flutter/material.dart';

import 'call_service.dart';
import 'incoming_call_screen.dart';

/// App khula rehte hue naye aane wale calls dikhata hai, jahan bhi ho wahin se.
class CallListener extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navKey;
  const CallListener({super.key, required this.child, required this.navKey});

  @override
  State<CallListener> createState() => _CallListenerState();
}

class _CallListenerState extends State<CallListener> {
  String? _shownFor;

  @override
  void initState() {
    super.initState();
    CallService.incoming().listen((snap) {
      if (snap.docs.isEmpty) return;
      final d = snap.docs.first;
      if (d.id == _shownFor) return;
      _shownFor = d.id;
      final data = d.data();
      widget.navKey.currentState?.push(MaterialPageRoute(
        builder: (_) => IncomingCallScreen(
          callId: d.id,
          callerName: (data['callerName'] ?? 'Unknown') as String,
          callerPhoto: data['callerPhoto'] as String?,
          isVideo: data['isVideo'] == true,
        ),
      ));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
