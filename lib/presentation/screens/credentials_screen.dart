/// BBZ Cloud Mobile - Zugangsdaten
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/presentation/widgets/credential_fields.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';

class CredentialsScreen extends ConsumerStatefulWidget {
  const CredentialsScreen({super.key});

  @override
  ConsumerState<CredentialsScreen> createState() => _CredentialsScreenState();
}

class _CredentialsScreenState extends ConsumerState<CredentialsScreen> {
  final _formKey = GlobalKey<FormState>();

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _webuntisUser = TextEditingController();
  final _webuntisPassword = TextEditingController();
  final _bbbPassword = TextEditingController();
  final _portalUser = TextEditingController();
  final _portalPassword = TextEditingController();
  final _securityPassword = TextEditingController();

  bool _webuntisSame = true;
  bool _portalSame = true;
  bool _securitySame = true;

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(_onEmailChanged);
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _email,
      _password,
      _webuntisUser,
      _webuntisPassword,
      _bbbPassword,
      _portalUser,
      _portalPassword,
      _securityPassword,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  UserRole _role = UserRole.student;
  Credentials _loaded = const Credentials();

  void _onEmailChanged() {
    final role = UserRole.forEmail(_email.text);
    if (role != _role) setState(() => _role = role);
  }

  Future<void> _load() async {
    final c = await CredentialService.instance.loadCredentials();
    if (!mounted) return;
    setState(() {
      _loaded = c;
      _email.text = c.email ?? '';
      _password.text = c.password ?? '';
      _webuntisUser.text = c.webuntisUsername ?? '';
      _webuntisPassword.text = c.webuntisPassword ?? '';
      _webuntisSame = c.webuntisPassword == null;
      _bbbPassword.text = c.bbbPassword ?? '';
      _portalUser.text = c.schulportalUsername ?? '';
      _portalPassword.text = c.schulportalPassword ?? '';
      _portalSame = c.schulportalPassword == null;
      _securityPassword.text = c.securityPassword ?? '';
      _securitySame = c.securityPassword == null;
      _loading = false;
    });
  }

  String? _own(bool same, TextEditingController c) =>
      same || c.text.isEmpty ? null : c.text;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    final teacher = _role == UserRole.teacher;
    final next = Credentials(
      email: _email.text.trim(),
      password: _password.text,
      webuntisUsername: _webuntisUser.text.trim(),
      // Lehrkräfte: eigenes WebUntis-Passwort, kein Rückgriff.
      webuntisPassword: _own(!teacher && _webuntisSame, _webuntisPassword),
      // Für Schüler:innen gibt es BBB und Schulportal nicht. Vorhandene
      // Werte bleiben trotzdem erhalten, falls die Rolle wieder wechselt.
      bbbPassword: teacher ? _own(false, _bbbPassword) : _loaded.bbbPassword,
      schulportalUsername: teacher
          ? _portalUser.text.trim()
          : _loaded.schulportalUsername,
      schulportalPassword: teacher
          ? _own(_portalSame, _portalPassword)
          : _loaded.schulportalPassword,
      securityPassword: _own(_securitySame, _securityPassword),
    );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final chat = await AccountService.saveCredentials(ref, next);
      if (!mounted) return;
      final ok = chat == null || chat == ChatSignInResult.ok;
      messenger.showSnackBar(
        SnackBar(
          content: Text(ok ? 'Zugangsdaten gespeichert' : chat.message),
          duration: Duration(seconds: ok ? 3 : 8),
        ),
      );
      if (ok) navigator.pop();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Speichern fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teacher = _role == UserRole.teacher;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zugangsdaten'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _loading || _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Speichern'),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: AutofillGroup(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    FormSection(
                      title: 'Schulkonto',
                      icon: Icons.account_circle_outlined,
                      subtitle:
                          'Für Chat, Moodle, Nextcloud, Intranet'
                          '${teacher ? ', Outlook und NotenApp' : ''}.',
                      children: [
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          autofillHints: const [
                            AutofillHints.email,
                            AutofillHints.username,
                          ],
                          validator: validateEmail,
                          decoration: InputDecoration(
                            labelText: 'E-Mail-Adresse',
                            prefixIcon: const Icon(Icons.alternate_email),
                            helperText: 'Erkannt als: ${_role.displayName}',
                          ),
                        ),
                        const SizedBox(height: 12),
                        PasswordField(
                          controller: _password,
                          label: 'Passwort',
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Bitte Passwort eingeben'
                              : null,
                        ),
                      ],
                    ),
                    FormSection(
                      title: 'WebUntis',
                      icon: Icons.calendar_month_outlined,
                      subtitle: teacher
                          ? 'Benutzername ist dein Kürzel, auch für die '
                                'NotenApp. WebUntis hat für Lehrkräfte ein '
                                'eigenes Passwort. Leer lassen, um dich selbst '
                                'anzumelden.'
                          : 'Leer lassen, um dich selbst anzumelden.',
                      children: [
                        TextFormField(
                          controller: _webuntisUser,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'Benutzername',
                            hintText: teacher ? 'z. B. MUS' : null,
                            prefixIcon: const Icon(Icons.badge_outlined),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        if (_webuntisUser.text.trim().isNotEmpty)
                          teacher
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: PasswordField(
                                    controller: _webuntisPassword,
                                    label: 'WebUntis-Passwort',
                                    autofillHints: null,
                                  ),
                                )
                              : SamePasswordField(
                                  same: _webuntisSame,
                                  onSameChanged: (v) =>
                                      setState(() => _webuntisSame = v),
                                  controller: _webuntisPassword,
                                  label: 'WebUntis-Passwort',
                                ),
                      ],
                    ),
                    if (teacher) ...[
                      FormSection(
                        title: 'BigBlueButton',
                        icon: Icons.videocam_outlined,
                        subtitle:
                            'BigBlueButton hat ein eigenes Passwort. Leer '
                            'lassen, um dich selbst anzumelden.',
                        children: [
                          PasswordField(
                            controller: _bbbPassword,
                            label: 'BigBlueButton-Passwort',
                            autofillHints: null,
                          ),
                        ],
                      ),
                      FormSection(
                        title: 'Schulportal SH',
                        icon: Icons.account_balance_outlined,
                        subtitle:
                            'Eigene Zugangsdaten des Landes. Leer '
                            'lassen, um dich selbst anzumelden.',
                        children: [
                          TextFormField(
                            controller: _portalUser,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              labelText: 'Benutzername',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          if (_portalUser.text.trim().isNotEmpty)
                            SamePasswordField(
                              same: _portalSame,
                              onSameChanged: (v) =>
                                  setState(() => _portalSame = v),
                              controller: _portalPassword,
                              label: 'Schulportal-Passwort',
                            ),
                        ],
                      ),
                    ],
                    FormSection(
                      title: 'Chat-Verschlüsselung',
                      icon: Icons.enhanced_encryption_outlined,
                      subtitle:
                          'Kennwort für verschlüsselte Unterhaltungen. '
                          'Meist dasselbe wie das Passwort.',
                      children: [
                        SamePasswordField(
                          same: _securitySame,
                          onSameChanged: (v) =>
                              setState(() => _securitySame = v),
                          controller: _securityPassword,
                          label: 'Verschlüsselungskennwort',
                          switchLabel: 'Gleich wie Passwort',
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Die Daten liegen verschlüsselt nur auf diesem '
                              'Gerät. Sie werden ausschließlich auf den Seiten '
                              'der Schule, von WebUntis und vom Schulportal '
                              'eingetragen.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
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
