import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/chat_service.dart';

/// DP (profile photo). Photo nahi ho to naam ka pehla akshar, group ho to icon.
class Avatar extends StatefulWidget {
  final String? photo;
  final String name;
  final bool isGroup;
  final double radius;
  const Avatar({
    super.key,
    this.photo,
    required this.name,
    this.isGroup = false,
    this.radius = 22,
  });

  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> {
  Uint8List? _bytes;
  String? _src;

  void _decode() {
    final p = widget.photo;
    if (p == _src) return;
    _src = p;
    try {
      _bytes = (p == null || p.isEmpty) ? null : base64Decode(p);
    } catch (_) {
      _bytes = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(Avatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _decode();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.name;
    return CircleAvatar(
      radius: widget.radius,
      backgroundImage: _bytes == null ? null : MemoryImage(_bytes!),
      child: _bytes != null
          ? null
          : (widget.isGroup
              ? const Icon(Icons.group)
              : Text(n.isEmpty ? '?' : n[0].toUpperCase())),
    );
  }
}

/// Text (base64) ko wapas photo banake dikhata hai. Tap karne par bada dikhta hai.
class Base64Image extends StatefulWidget {
  final String b64;
  final double width;
  const Base64Image({super.key, required this.b64, this.width = 240});

  @override
  State<Base64Image> createState() => _Base64ImageState();
}

class _Base64ImageState extends State<Base64Image> {
  late final Uint8List _bytes = base64Decode(widget.b64);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
            ),
            body: Center(
              child: InteractiveViewer(child: Image.memory(_bytes)),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          _bytes,
          width: widget.width,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (c, e, s) => SizedBox(
              width: widget.width,
              height: 80,
              child: const Icon(Icons.broken_image)),
        ),
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}

/// 4 digit PIN poochta hai. Cancel karne par null.
Future<String?> askPin(BuildContext context, String title) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 24, letterSpacing: 8),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(counterText: ''),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (c.text.length == 4) Navigator.pop(ctx, c.text);
          },
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// PIN poochke sahi hai ya nahi batata hai.
Future<bool> verifyPin(BuildContext context, {String title = 'PIN daalo'}) async {
  final pin = await askPin(context, title);
  if (pin == null) return false;
  final ok = await ChatService.checkPin(pin);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('PIN galat hai')));
  }
  return ok;
}

/// PIN pehle se set nahi hai to naya banwata hai.
Future<bool> ensurePinSet(BuildContext context) async {
  if (await ChatService.hasPin()) return true;
  if (!context.mounted) return false;
  final pin = await askPin(context, 'Chat lock ke liye naya 4 digit PIN banao');
  if (pin == null) return false;
  await ChatService.setPin(pin);
  return true;
}

/// Haan / Nahi poochta hai.
Future<bool> confirmDialog(BuildContext context, String title, String text) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nahi')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Haan')),
      ],
    ),
  );
  return r == true;
}
