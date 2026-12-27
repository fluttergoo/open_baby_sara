import 'package:easy_localization/easy_localization.dart';

String getFirebaseAuthErrorMessage(String code) =>
    switch (code) {
      'invalid-email' => 'invalid_email',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' => 'auth_error_wrong_credentials',
      'email-already-in-use' => 'account_already_exists_message',
      'weak-password' => 'min_6_characters',
      'requires-recent-login' => 'auth_error_recent_login',
      'too-many-requests' => 'too_many_requests',
      'network-request-failed' => 'load_error_body',
      _ => 'auth_error_generic',
    }.tr();
