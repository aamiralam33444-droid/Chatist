import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/chat_service.dart';
import '../widgets/common.dart';
import 'agora_config.dart';
import 'call_service.dart';

/// Call ke andar ki screen: ringing bhi, aur jud jaane ke baad bhi.
class CallScreen extends StatefulWidget {
  final String callId;
  final String otherName;
  final String? otherPhoto;
  final bool isVideo;
  final bool isCaller;
  const CallScreen({
    super.key,
    required this.callId,
    required this.otherName,
    this.otherPhoto,
    required this.isVideo,
    required this.isCaller,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  RtcEngine? _engine;
  int? _remoteUid;
  bool _joined = false;
  bool _muted = false;
  bool _speaker = true;
  bool _frontCamera = true;
  bool _ending = false;
  DateTime? _connectedAt;
  String _status = 'ringing';

  @override
  void initState() {
    super.initState();
    _listenCallDoc();
    if (!widget.isCaller) {
      // Callee ne Accept kiya hai, seedha jud jaate hain.
      _join();
    }
  }

  void _listenCallDoc() {
    CallService.call(widget.callId).listen((d) {
      final data = d.data();
      if (data == null) return;
      final status = (data['status'] ?? '') as String;
      if (!mounted) return;
      setState(() => _status = status);
      if (status == 'accepted' && widget.isCaller && !_joined) {
        _join();
      }
      if (status == 'rejected' ||
          status == 'ended' ||
          status == 'cancelled') {
        _leave(alreadyUpdated: true);
      }
    });
  }

  Future<void> _join() async {
    try {
      await [Permission.microphone, if (widget.isVideo) Permission.camera]
          .request();
      _engine = createAgoraRtcEngine();
      await _engine!.initialize(
          RtcEngineContext(appId: AgoraConfig.appId));
      _engine!.registerEventHandler(RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          if (mounted) {
            setState(() {
              _joined = true;
              _connectedAt = DateTime.now();
            });
          }
        },
        onUserJoined: (connection, remoteUid, elapsed) {
          if (mounted) setState(() => _remoteUid = remoteUid);
        },
        onUserOffline: (connection, remoteUid, reason) {
          if (mounted) setState(() => _remoteUid = null);
          _leave();
        },
      ));
      if (widget.isVideo) {
        await _engine!.enableVideo();
        await _engine!.startPreview();
      } else {
        await _engine!.disableVideo();
      }
      await _engine!.setDefaultAudioRouteToSpeakerphone(widget.isVideo);
      _speaker = widget.isVideo;
      await _engine!.joinChannel(
        token: '',
        channelId: widget.callId,
        uid: 0,
        options: ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Call error: $e')));
      }
      _leave();
    }
  }

  Future<void> _leave({bool alreadyUpdated = false}) async {
    if (_ending) return;
    _ending = true;
    try {
      await _engine?.leaveChannel();
      await _engine?.release();
    } catch (_) {}
    if (!alreadyUpdated) {
      try {
        if (widget.isCaller && !_joined) {
          await CallService.cancel(widget.callId);
        } else {
          await CallService.end(widget.callId);
        }
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleMute() async {
    _muted = !_muted;
    await _engine?.muteLocalAudioStream(_muted);
    setState(() {});
  }

  Future<void> _toggleSpeaker() async {
    _speaker = !_speaker;
    await _engine?.setEnableSpeakerphone(_speaker);
    setState(() {});
  }

  Future<void> _switchCamera() async {
    _frontCamera = !_frontCamera;
    await _engine?.switchCamera();
    setState(() {});
  }

  String get _statusText {
    if (_status == 'rejected') return 'Call reject ho gayi';
    if (_status == 'cancelled') return 'Call cancel ho gayi';
    if (_status == 'ended') return 'Call khatam';
    if (_joined && _remoteUid != null) return 'Connected';
    if (_joined) return 'Ring ho raha hai...';
    return widget.isCaller ? 'Calling...' : 'Connecting...';
  }

  @override
  void dispose() {
    _engine?.leaveChannel();
    _engine?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showRemoteVideo = widget.isVideo && _remoteUid != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              if (showRemoteVideo)
                Positioned.fill(
                  child: AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _engine!,
                      canvas: VideoCanvas(uid: _remoteUid),
                      connection:
                          RtcConnection(channelId: widget.callId),
                    ),
                  ),
                )
              else
                Positioned.fill(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Avatar(
                            photo: widget.otherPhoto,
                            name: widget.otherName,
                            radius: 56),
                        const SizedBox(height: 16),
                        Text(widget.otherName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(_statusText,
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
              if (widget.isVideo && _joined)
                Positioned(
                  right: 16,
                  top: 16,
                  width: 110,
                  height: 150,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AgoraVideoView(
                      controller: VideoViewController(
                        rtcEngine: _engine!,
                        canvas: const VideoCanvas(uid: 0),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _CallBtn(
                      icon: _muted ? Icons.mic_off : Icons.mic,
                      bg: Colors.white24,
                      onTap: _toggleMute,
                    ),
                    const SizedBox(width: 20),
                    _CallBtn(
                      icon: Icons.call_end,
                      bg: Colors.red,
                      onTap: () => _leave(),
                    ),
                    const SizedBox(width: 20),
                    if (widget.isVideo)
                      _CallBtn(
                        icon: Icons.cameraswitch,
                        bg: Colors.white24,
                        onTap: _switchCamera,
                      )
                    else
                      _CallBtn(
                        icon: _speaker
                            ? Icons.volume_up
                            : Icons.hearing,
                        bg: Colors.white24,
                        onTap: _toggleSpeaker,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallBtn extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final VoidCallback onTap;
  const _CallBtn({required this.icon, required this.bg, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: CircleAvatar(
        radius: 28,
        backgroundColor: bg,
        child: Icon(icon, color: Colors.white),
      ),
    );
  }
}
