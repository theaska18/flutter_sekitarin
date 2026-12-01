import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthStore>().register(
            email: _email.text,
            password: _password.text,
            passwordConfirmation: _confirm.text,
            displayName: _name.text,
            username: _username.text,
          );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Daftar'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(UiText.t(context, 'Buat akun Sekitar'),
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                      UiText.t(context,
                          'Akun personal dibuat otomatis. Akun usaha bisa ditambah nanti.'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Nama'),
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                            ? UiText.t(context, 'Nama wajib diisi')
                            : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _username,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Username'),
                      prefixText: '@',
                      helperText: UiText.t(context,
                          '3–40 karakter: huruf kecil, angka, titik, atau garis bawah.'),
                      prefixIcon: const Icon(Icons.alternate_email),
                    ),
                    validator: (value) => validUsername(value ?? '')
                        ? null
                        : UiText.t(context, 'Username tidak valid'),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Email'),
                      prefixIcon: const Icon(Icons.mail_outline),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty || !text.contains('@')) {
                        return UiText.t(context, 'Email tidak valid');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Password'),
                      helperText: UiText.t(context, 'Minimal 8 karakter'),
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                    validator: (value) => (value == null || value.length < 8)
                        ? UiText.t(context, 'Minimal 8 karakter')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirm,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Ulangi password'),
                      prefixIcon: const Icon(Icons.lock_reset),
                    ),
                    validator: (value) => value == _password.text
                        ? null
                        : UiText.t(context, 'Konfirmasi password tidak sama'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(UiText.t(context, 'Daftar')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
