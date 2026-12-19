import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backend_error.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_button.dart';

/// Email and password: signs in, or creates an account with a name.
/// Pops itself once signed in, uncovering the app.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const SignInScreen()));

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isNewAccount = false;
  bool _isSending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Checks what can be checked here, so the user isn't sent to the server
  /// with an empty field.
  String? _problem() {
    if (_isNewAccount && _name.text.trim().isEmpty) return 'Как вас зовут?';
    final email = _email.text.trim();
    if (!email.contains('@') || email.endsWith('@')) {
      return 'Проверьте адрес почты.';
    }
    if (_password.text.length < 6) {
      return 'Пароль — не меньше 6 символов.';
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final state = AppScope.read(context);
    final navigator = Navigator.of(context);
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      if (_isNewAccount) {
        await state.signUp(
          name: _name.text,
          email: _email.text,
          password: _password.text,
        );
      } else {
        await state.signIn(email: _email.text, password: _password.text);
      }
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeError(
          error,
          fallback: 'Не получилось. Проверьте интернет и попробуйте ещё раз.',
        );
      });
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final error = _error;

    Widget field(
      TextEditingController controller, {
      required String placeholder,
      TextInputType? keyboardType,
      bool obscureText = false,
      Iterable<String>? autofillHints,
      TextInputAction action = TextInputAction.next,
    }) {
      return CupertinoTextField(
        controller: controller,
        placeholder: placeholder,
        keyboardType: keyboardType,
        obscureText: obscureText,
        autofillHints: autofillHints,
        autocorrect: false,
        textInputAction: action,
        onSubmitted: action == TextInputAction.done ? (_) => _submit() : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        style: theme.textTheme.bodyLarge,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: AppShadows.card,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Text(
                _isNewAccount ? 'Новый аккаунт' : 'Вход',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                _isNewAccount
                    ? 'Имя увидит бариста, когда отсканирует ваш код.'
                    : 'Войдите по почте и паролю.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 28),
              if (_isNewAccount) ...[
                field(
                  _name,
                  placeholder: 'Имя',
                  autofillHints: const [AutofillHints.givenName],
                ),
                const SizedBox(height: 12),
              ],
              field(
                _email,
                placeholder: 'Почта',
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              const SizedBox(height: 12),
              field(
                _password,
                placeholder: 'Пароль',
                obscureText: true,
                autofillHints: [
                  _isNewAccount
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                action: TextInputAction.done,
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.error,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              AppButton(
                label: _isNewAccount ? 'Создать аккаунт' : 'Войти',
                isLoading: _isSending,
                onPressed: _submit,
              ),
              const SizedBox(height: 8),
              CupertinoButton(
                onPressed: _isSending
                    ? null
                    : () => setState(() {
                        _isNewAccount = !_isNewAccount;
                        _error = null;
                      }),
                child: Text(
                  _isNewAccount
                      ? 'Уже есть аккаунт? Войти'
                      : 'Нет аккаунта? Зарегистрироваться',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
