import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController(), _pass = TextEditingController();
  bool _signup = false, _busy = false;
  String? _msg;
  final _auth = Supabase.instance.client.auth;

  Future<void> _run(Future<void> Function() f) async {
    setState(() { _busy = true; _msg = null; });
    try { await f(); } on AuthException catch (e) { setState(() => _msg = e.message); }
    catch (_) { setState(() => _msg = 'No se pudo completar la operación.'); }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() => _run(() async {
        if (_signup) {
          final r = await _auth.signUp(email: _email.text.trim(), password: _pass.text);
          if (r.session == null) setState(() => _msg = 'Te enviamos un correo para confirmar tu cuenta.');
        } else {
          await _auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
        }
      });

  Future<void> _reset() => _run(() async {
        if (_email.text.trim().isEmpty) { setState(() => _msg = 'Ingresá tu correo primero.'); return; }
        await _auth.resetPasswordForEmail(_email.text.trim());
        setState(() => _msg = 'Si el correo existe, te enviamos un enlace para recuperar la contraseña.');
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: Center(child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(children: [
            Container(width: 84, height: 84,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [CC.emerald, CC.emeraldSoft]),
                boxShadow: [BoxShadow(color: CC.emerald.withOpacity(.35), blurRadius: 30)]),
              child: const Icon(Icons.eco_rounded, size: 44, color: CC.black)),
            const SizedBox(height: 18),
            Text('Cultivo Control', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Tus plantas, con memoria e inteligencia', style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 32),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Correo electrónico')),
            const SizedBox(height: 12),
            TextField(controller: _pass, obscureText: true, autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Contraseña'), onSubmitted: (_) => _submit()),
            if (_msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_msg!, textAlign: TextAlign.center, style: const TextStyle(color: CC.yellow))),
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _submit, child: _busy
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_signup ? 'Crear cuenta' : 'Ingresar')),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _auth.signInWithOAuth(OAuthProvider.google, redirectTo: 'cultivocontrol://login-callback')),
                icon: const Icon(Icons.g_mobiledata_rounded, size: 28), label: const Text('Continuar con Google'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50))),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _auth.signInWithOAuth(OAuthProvider.apple, redirectTo: 'cultivocontrol://login-callback')),
                icon: const Icon(Icons.apple_rounded), label: const Text('Continuar con Apple'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50))),
            const SizedBox(height: 12),
            TextButton(onPressed: () => setState(() => _signup = !_signup), child: Text(_signup ? 'Ya tengo cuenta' : 'Crear una cuenta')),
            if (!_signup) TextButton(onPressed: _busy ? null : _reset, child: const Text('Olvidé mi contraseña')),
          ])),
        ))),
      );
}
