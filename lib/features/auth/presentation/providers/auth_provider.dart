import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/domain/repositories/auth_repository.dart';

enum AuthStatus {
  initializing,
  needsSetup,
  unauthenticated,
  authenticated,
  locked,
}

class AuthState {
  const AuthState({
    required this.status,
    this.currentUser,
    this.isLoading = false,
    this.errorMessage,
  });

  final AuthStatus status;
  final UserEntity? currentUser;
  final bool isLoading;
  final String? errorMessage;

  AuthState copyWith({
    AuthStatus? status,
    UserEntity? currentUser,
    bool clearUser = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      currentUser: clearUser ? null : (currentUser ?? this.currentUser),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return LocalAuthRepository(
    db: ref.watch(appDatabaseProvider),
    secureStorage: ref.watch(secureStorageProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repo)
      : super(const AuthState(status: AuthStatus.initializing)) {
    initialize();
  }

  final AuthRepository _repo;
  Timer? _autoLockTimer;

  Future<void> initialize() async {
    try {
      final hasUsers = await _repo.hasAnyUser();
      if (!hasUsers) {
        state = const AuthState(status: AuthStatus.needsSetup);
        return;
      }

      final restored = await _repo.restoreActiveSession();
      if (restored != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          currentUser: restored,
        );
        _resetAutoLockTimer();
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: e.toString(),
      );
    }
  }

  void recordUserActivity() {
    if (state.status == AuthStatus.authenticated) {
      _resetAutoLockTimer();
    }
  }

  void _resetAutoLockTimer() {
    _autoLockTimer?.cancel();
    _autoLockTimer = Timer(
      const Duration(minutes: AppConstants.defaultAutoLockMinutes),
      lockSession,
    );
  }

  Future<bool> setupInitialOwner({
    required String storeName,
    required String fullName,
    required String username,
    required String password,
    required String pin,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repo.setupInitialOwner(
        storeName: storeName,
        fullName: fullName,
        username: username,
        password: password,
        pin: pin,
      );
      state = AuthState(
        status: AuthStatus.authenticated,
        currentUser: user,
      );
      _resetAutoLockTimer();
      return true;
    } on AppFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> loginWithPassword({
    required String username,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repo.loginWithPassword(
        username: username,
        password: password,
      );
      state = AuthState(
        status: AuthStatus.authenticated,
        currentUser: user,
      );
      _resetAutoLockTimer();
      return true;
    } on AppFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> loginWithPin({
    required String username,
    required String pin,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repo.loginWithPin(username: username, pin: pin);
      state = AuthState(
        status: AuthStatus.authenticated,
        currentUser: user,
      );
      _resetAutoLockTimer();
      return true;
    } on AppFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> lockSession() async {
    _autoLockTimer?.cancel();
    if (state.currentUser == null) return;
    await _repo.lockActiveSession();
    state = state.copyWith(status: AuthStatus.locked, clearError: true);
  }

  Future<bool> unlockWithPin(String pin) async {
    final user = state.currentUser;
    if (user == null) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final unlocked = await _repo.unlockWithPin(userId: user.id, pin: pin);
      state = AuthState(
        status: AuthStatus.authenticated,
        currentUser: unlocked,
      );
      _resetAutoLockTimer();
      return true;
    } on AppFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> logout() async {
    _autoLockTimer?.cancel();
    final user = state.currentUser;
    if (user != null) {
      await _repo.logout(user.id);
    }
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(authRepositoryProvider));
});
