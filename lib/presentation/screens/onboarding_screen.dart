/// BBZ Cloud Mobile - Einrichtung beim ersten Start
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/widgets/credential_fields.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';

const _studentDomain = '@sus.bbz-rd-eck.de';
const _teacherDomain = '@bbz-rd-eck.de';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _webuntisUser = TextEditingController();
  final _webuntisPassword = TextEditingController();
  final _bbbPassword = TextEditingController();
  final _portalUser = TextEditingController();

  bool _storePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _webuntisUser.dispose();
    _webuntisPassword.dispose();
    _bbbPassword.dispose();
    _portalUser.dispose();
    super.dispose();
  }

  bool get _hasAt => _email.text.contains('@');
  UserRole get _role => UserRole.forEmail(_email.text);

  void _appendDomain(String domain) {
    _email.text = '${_email.text.trim()}$domain';
    _email.selection = TextSelection.collapsed(offset: _email.text.length);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    final teacher = _role == UserRole.teacher;
    final creds = Credentials(
      email: _email.text.trim(),
      password: _storePassword ? _password.text : null,
      webuntisUsername: _webuntisUser.text.trim(),
      // Lehrkräfte haben in WebUntis und BBB eigene Passwörter.
      webuntisPassword: teacher ? _nonEmpty(_webuntisPassword.text) : null,
      bbbPassword: teacher ? _nonEmpty(_bbbPassword.text) : null,
      schulportalUsername: teacher ? _portalUser.text.trim() : null,
    );

    try {
      final result = await AccountService.saveCredentials(ref, creds);
      if (!mounted) return;
      if (result == ChatSignInResult.rejected) {
        setState(() {
          _busy = false;
          _error = result!.message;
        });
        return;
      }
      if (result == ChatSignInResult.offline ||
          result == ChatSignInResult.failed) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result!.message)));
      }
      await ref.read(settingsProvider.notifier).completeFirstLaunch();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Speichern fehlgeschlagen: $e';
      });
    }
  }

  Future<void> _continueAnyway() async {
    await ref.read(settingsProvider.notifier).completeFirstLaunch();
  }

  static String? _nonEmpty(String v) => v.isEmpty ? null : v;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final teacher = _role == UserRole.teacher;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 88,
                          height: 88,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Image.asset('assets/icon.png'),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Willkommen in der BBZ Cloud',
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Melde dich einmal mit deinem Schulkonto an – danach '
                        'öffnen sich Chat, Moodle, WebUntis & Co. ohne '
                        'weitere Anmeldung.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [
                          AutofillHints.email,
                          AutofillHints.username,
                        ],
                        validator: validateEmail,
                        decoration: InputDecoration(
                          labelText: 'Schul-E-Mail',
                          hintText: 'vorname.nachname$_studentDomain',
                          prefixIcon: const Icon(Icons.alternate_email),
                          helperText:
                              _hasAt && validateEmail(_email.text) == null
                              ? 'Erkannt als: ${_role.displayName}'
                              : null,
                        ),
                      ),
                      if (_email.text.trim().isNotEmpty && !_hasAt)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              ActionChip(
                                avatar: const Icon(
                                  Icons.school_outlined,
                                  size: 18,
                                ),
                                label: const Text(_studentDomain),
                                onPressed: () => _appendDomain(_studentDomain),
                              ),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.person_outline,
                                  size: 18,
                                ),
                                label: const Text(_teacherDomain),
                                onPressed: () => _appendDomain(_teacherDomain),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                      PasswordField(
                        controller: _password,
                        label: 'Passwort',
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _busy ? null : _submit(),
                        validator: (v) =>
                            (_storePassword && (v == null || v.isEmpty))
                            ? 'Bitte Passwort eingeben'
                            : null,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Passwort auf diesem Gerät speichern',
                        ),
                        subtitle: const Text(
                          'Nötig für die automatische Anmeldung in den Apps.',
                        ),
                        value: _storePassword,
                        onChanged: (v) => setState(() => _storePassword = v),
                      ),
                      Theme(
                        data: theme.copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 8),
                          title: const Text('Weitere Zugangsdaten (optional)'),
                          subtitle: Text(
                            teacher
                                ? 'WebUntis und BigBlueButton haben eigene '
                                      'Passwörter. Du kannst sie auch später '
                                      'in den Einstellungen eintragen.'
                                : 'Abweichende Passwörter kannst du später '
                                      'in den Einstellungen eintragen.',
                          ),
                          children: [
                            TextFormField(
                              controller: _webuntisUser,
                              autocorrect: false,
                              decoration: InputDecoration(
                                labelText: 'WebUntis-Benutzername',
                                helperText: teacher
                                    ? 'Dein Kürzel – auch für die NotenApp'
                                    : null,
                                prefixIcon: const Icon(
                                  Icons.calendar_month_outlined,
                                ),
                              ),
                            ),
                            if (teacher) ...[
                              const SizedBox(height: 12),
                              PasswordField(
                                controller: _webuntisPassword,
                                label: 'WebUntis-Passwort',
                                autofillHints: null,
                              ),
                              const SizedBox(height: 12),
                              PasswordField(
                                controller: _bbbPassword,
                                label: 'BigBlueButton-Passwort',
                                autofillHints: null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _portalUser,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Schulportal-SH-Benutzername',
                                  prefixIcon: Icon(
                                    Icons.account_balance_outlined,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Card(
                          color: scheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: scheme.onErrorContainer,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: TextStyle(
                                      color: scheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Text('Anmelden'),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy ? null : _continueAnyway,
                          child: const Text('Trotzdem fortfahren'),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text(
                        'Deine Zugangsdaten bleiben verschlüsselt auf diesem '
                        'Gerät und werden nur auf den Seiten der Schule, von '
                        'WebUntis und vom Schulportal eingetragen.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
