import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:vibration/vibration.dart';

import '../widgets/common.dart';
import 'call_screen.dart';
import 'call_service.dart';

final AudioPlayer _ringPlayer = AudioPlayer();
bool _usingCustomRingtone = false;

/// assets/ringtone.mp3 ho to wahi bajti hai (apni legal ringtone daal sakte ho),
/// nahi to phone ki normal ringtone bajti hai. Saath mein vibration bhi hoti hai.
Future<void> _startRinging() async {
  var hasCustom = false;
  try {
    await rootBundle.load('assets/ringtone.mp3');
    hasCustom = true;
  } catch (_) {
    hasCustom = false;
  }
  _usingCustomRingtone = hasCustom;
  if (hasCustom) {
    try {
      await _ringPlayer.setReleaseMode(ReleaseMode.loop);
      await _ringPlayer.play(AssetSource('ringtone.mp3'));
    } catch (_) {
      _usingCustomRingtone = false;
    }
  }
  if (!_usingCustomRingtone) {
    FlutterRingtonePlayer().play(
      android: AndroidSounds.ringtone,
      ios: IosSounds.electronic,
      looping: true,
      volume: 1.0,
      asAlarm: false,
    );
  }
  Vibration.hasVibrator().then((has) {
    if (has == true) {
      Vibration.vibrate(pattern: [0, 800, 400, 800, 400], repeat: 1);
    }
  });
}

Future<void> _stopRinging() async {
  if (_usingCustomRingtone) {
    await _ringPlayer.stop();
  } else {
    FlutterRingtonePlayer().stop();
  }
  Vibration.cancel();
}

/// Jab koi call aaye to ye screen khulti hai.
class IncomingCallScreen extends StatefulWidget {
  final String callId;
  final String callerName;
  final String? callerPhoto;
  final bool isVideo;
  const IncomingCallScreen({
    super.key,
    required this.callId,
    required this.callerName,
    this.callerPhoto,
    required this.isVideo,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with SingleTickerProviderStateMixin {
  bool _handled = false;
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _startRinging();
    CallService.call(widget.callId).listen((d) {
      final status = (d.data()?['status'] ?? '') as String;
      if (!_handled && mounted && status == 'cancelled') {
        _handled = true;
        _stopRinging();
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _stopRinging();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_handled) return;
    _handled = true;
    _stopRinging();
    final nav = Navigator.of(context);
    try {
      await CallService.accept(widget.callId);
      nav.pushReplacement(MaterialPageRoute(
        builder: (_) => CallScreen(
          callId: widget.callId,
          otherName: widget.callerName,
          otherPhoto: widget.callerPhoto,
          isVideo: widget.isVideo,
          isCaller: false,
        ),
      ));
    } catch (_) {
      nav.pop();
    }
  }

  Future<void> _reject() async {
    if (_handled) return;
    _handled = true;
    _stopRinging();
    try {
      await CallService.reject(widget.callId);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B2320), Color(0xFF000000)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),
                Text(
                  widget.isVideo ? 'Incoming video call' : 'Incoming call',
                  style: const TextStyle(color: Colors.white60, fontSize: 16),
                ),
                const SizedBox(height: 28),
                _GlowAvatar(
                  anim: _anim,
                  photo: widget.callerPhoto,
                  name: widget.callerName,
                ),
                const SizedBox(height: 20),
                Text(widget.callerName,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
                SizedBox(
                  height: 48,
                  child: _Waveform(anim: _anim),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 40, vertical: 36),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _ActionButton(
                        color: const Color(0xFFE53935),
                        icon: Icons.call_end,
                        label: 'Reject',
                        onTap: _reject,
                      ),
                      _ActionButton(
                        color: const Color(0xFF2ECC71),
                        icon: Icons.call,
                        label: 'Accept',
                        onTap: _accept,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar ke peeche dheere-dheere phailta/sikudta hua glow.
class _GlowAvatar extends StatelessWidget {
  final Animation<double> anim;
  final String? photo;
  final String name;
  const _GlowAvatar({required this.anim, this.photo, required this.name});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final t = (sin(anim.value * 2 * pi) + 1) / 2; // 0..1
        return Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2ECC71).withOpacity(0.25 + t * 0.25),
                blurRadius: 24 + t * 20,
                spreadRadius: 2 + t * 6,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Avatar(photo: photo, name: name, radius: 58),
    );
  }
}

/// Ringing ke waqt upar-neeche hilti hui, dheere dheere badalti hui bars.
class _Waveform extends StatelessWidget {
  final Animation<double> anim;
  const _Waveform({required this.anim});

  @override
  Widget build(BuildContext context) {
    const barCount = 24;
    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(barCount, (i) {
            final phase = i * 0.35;
            final h = 6 +
                18 *
                    (0.5 +
                        0.5 *
                            sin(anim.value * 2 * pi * 1.6 + phase));
            return Container(
              width: 3,
              height: h,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF2ECC71).withOpacity(0.85),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionButton({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: CircleAvatar(
            radius: 32,
            backgroundColor: color,
            child: Icon(icon, color: Colors.white, size: 28),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}
