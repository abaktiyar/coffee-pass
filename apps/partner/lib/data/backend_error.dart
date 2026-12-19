import 'package:supabase_flutter/supabase_flutter.dart';

/// A problem the barista can act on, already worded for them.
class BackendException implements Exception {
  const BackendException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Russian text for an error, or [fallback] when there is nothing more
/// specific to say.
String describeError(Object error, {required String fallback}) {
  if (error is BackendException) return error.message;
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Неверная почта или пароль.',
      'email_not_confirmed' => 'Сначала подтвердите почту по ссылке из письма.',
      'over_request_rate_limit' => 'Слишком много попыток. Подождите минуту.',
      _ => fallback,
    };
  }
  return fallback;
}
