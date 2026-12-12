import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/chat_service.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _picker = ImagePicker();

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickDp() async {
    try {
      final XFile? f = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 256,
        maxHeight: 256,
        imageQuality: 60,
      );
      if (f == null) return;
      final b64 = base64Encode(await f.readAsBytes());
      await ChatService.setPhoto(b64);
      _msg('DP lag gayi');
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _removeDp() async {
    try {
      await ChatService.setPhoto('');
      _msg('DP hata di');
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _editName(String current) async {
    final ctrl = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Naam badlo'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      await ChatService.setName(name);
      _msg('Naam badal gaya');
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _changePin() async {
    try {
      if (await ChatService.hasPin()) {
        if (!mounted) return;
        final ok = await verifyPin(context, title: 'Purana PIN daalo');
        if (!ok) return;
      }
      if (!mounted) return;
      final pin = await askPin(context, 'Naya 4 digit PIN');
      if (pin == null) return;
      await ChatService.setPin(pin);
      _msg('PIN save ho gaya');
    } catch (e) {
      _msg('Error: $e');
    }
  }

  Future<void> _logout() async {
    final nav = Navigator.of(context);
    ChatService.reset();
    nav.popUntil((r) => r.isFirst);
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ChatService.myProfile(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final n = (u['name'] ?? '') as String;
          final username = (u['username'] ?? '') as String;
          final name = n.isNotEmpty ? n : username;
          final photo = (u['photo'] ?? '') as String;
          return ListView(
            children: [
              const SizedBox(height: 24),
              Center(
                child: Stack(
                  children: [
                    Avatar(photo: photo, name: name, radius: 56),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: const Color(0xFF128C7E),
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.camera_alt,
                              size: 18, color: Colors.white),
                          onPressed: _pickDp,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(name,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
              ),
              Center(child: Text('@$username')),
              const SizedBox(height: 12),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.person),
                title: const Text('Naam badlo'),
                subtitle: Text(name),
                onTap: () => _editName(n),
              ),
              ListTile(
                leading: const Icon(Icons.image),
                title: const Text('DP lagao / badlo'),
                onTap: _pickDp,
              ),
              if (photo.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('DP hatao'),
                  onTap: _removeDp,
                ),
              ListTile(
                leading: const Icon(Icons.lock),
                title: const Text('Chat lock PIN'),
                subtitle: const Text('PIN banao ya badlo'),
                onTap: _changePin,
              ),
              const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Chatist'),
                subtitle: Text('Version 1.0'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Logout',
                    style: TextStyle(color: Colors.red)),
                onTap: _logout,
              ),
            ],
          );
        },
      ),
    );
  }
}
