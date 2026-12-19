import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../data/backend_error.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_button.dart';

/// Email and password of the staff account the Coffee Pass team gave out.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSending = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_email.text.contains('@') || _password.text.isEmpty) {
      setState(() => _error = 'Введите почту и пароль.');
      return;
    }
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      await AppScope.read(
        context,
      ).signIn(email: _email.text, password: _password.text);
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
      required Iterable<String> autofillHints,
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
        decoration: cardDecoration(context),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            children: [
              Text('Coffee Pass', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Для кофеен. Войдите с почтой и паролем, которые выдала '
                'команда Coffee Pass.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 28),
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
                autofillHints: const [AutofillHints.password],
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
              if (_isSending)
                const SizedBox(
                  height: 54,
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else
                AppButton(label: 'Войти', onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
