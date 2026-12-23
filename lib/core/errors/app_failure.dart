/// Base failure type for domain and data layers.
sealed class AppFailure implements Exception {
  const AppFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => code != null ? '[$code] $message' : message;
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message, {super.code = 'VALIDATION_ERROR'});
}

final class AuthenticationFailure extends AppFailure {
  const AuthenticationFailure(super.message, {super.code = 'AUTH_ERROR'});
}

final class PermissionDeniedFailure extends AppFailure {
  const PermissionDeniedFailure(
    super.message, {
    super.code = 'PERMISSION_DENIED',
  });
}

final class DatabaseFailure extends AppFailure {
  const DatabaseFailure(super.message, {super.code = 'DB_ERROR'});
}

final class NotFoundFailure extends AppFailure {
  const NotFoundFailure(super.message, {super.code = 'NOT_FOUND'});
}
