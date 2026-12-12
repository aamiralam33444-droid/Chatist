import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _signup = false;
  bool _loading = false;
  bool _hide = true;

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    final username = _user.text.trim().toLowerCase();
    final password = _pass.text;
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
      _msg('Username 3 se 20 akshar ka ho: a-z, 0-9 ya _ (space nahi)');
      return;
    }
    if (password.length < 6) {
      _msg('Password kam se kam 6 akshar ka rakho');
      return;
    }
    setState(() => _loading = true);
    // Username ko andar se email jaisa bana dete hain (Firebase free mein chalta hai).
    final email = '$username@chatist.app';
    try {
      if (_signup) {
        await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);
      } else {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          _msg('Ye username pehle se le liya gaya hai');
          break;
        case 'weak-password':
          _msg('Password kamzor hai, lamba rakho');
          break;
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          _msg('Username ya password galat hai');
          break;
        case 'operation-not-allowed':
          _msg('Firebase mein Email/Password provider ON karo');
          break;
        case 'network-request-failed':
          _msg('Internet check karo');
          break;
        default:
          _msg(e.message ?? 'Error: ${e.code}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.chat_bubble_rounded,
                    size: 72, color: Color(0xFF128C7E)),
                const SizedBox(height: 16),
                const Text('Chatist',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(_signup ? 'Naya account banao' : 'Login karo',
                    textAlign: TextAlign.center),
                const SizedBox(height: 24),
                TextField(
                  controller: _user,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: _hide,
                  onSubmitted: (_) => _loading ? null : _submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _hide ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_signup ? 'Account banao' : 'Login'),
                ),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => setState(() => _signup = !_signup),
                  child: Text(_signup
                      ? 'Account hai? Login karo'
                      : 'Naya account banao'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
