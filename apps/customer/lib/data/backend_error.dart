import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// A problem the user can act on, already worded for them.
class BackendException implements Exception {
  const BackendException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Russian text for an error from the backend, or [fallback] when there is
/// nothing more specific to say.
String describeError(Object error, {required String fallback}) {
  if (error is BackendException) return error.message;
  if (error is SocketException || error is TimeoutException) {
    return 'Нет соединения. Проверьте интернет и попробуйте ещё раз.';
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Неверная почта или пароль.',
      'email_not_confirmed' => 'Сначала подтвердите почту по ссылке из письма.',
      'user_already_exists' ||
      'email_exists' => 'Эта почта уже зарегистрирована. Войдите.',
      'weak_password' => 'Слишком простой пароль: нужно хотя бы 6 символов.',
      'email_address_invalid' => 'Проверьте адрес почты.',
      'over_request_rate_limit' ||
      'over_email_send_rate_limit' => 'Слишком много попыток. Подождите минуту.',
      _ => fallback,
    };
  }
  if (error is PostgrestException) {
    // The database's functions raise plain codes (see backend/README.md).
    return switch (error.message) {
      'NO_ACTIVE_SUBSCRIPTION' => 'Нет активной подписки.',
      'NO_CUPS_LEFT' => 'Чашки на этот месяц закончились.',
      'DAILY_LIMIT' => 'На сегодня чашки закончились. Приходите завтра!',
      'ALREADY_SUBSCRIBED' => 'У вас уже есть подписка.',
      'PLAN_NOT_FOUND' => 'Этот тариф больше недоступен.',
      'PAYMENTS_NOT_AVAILABLE' => 'Оплата пока недоступна.',
      _ => fallback,
    };
  }
  return fallback;
}
