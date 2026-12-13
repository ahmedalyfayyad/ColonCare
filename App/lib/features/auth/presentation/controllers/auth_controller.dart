import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/auth/domain/entities/user_en.dart' as app_user;
import 'package:coloncare/features/auth/domain/usecases/check_auth_status_usecase.dart';
import 'package:coloncare/features/auth/domain/usecases/login_usecase.dart';
import 'package:coloncare/features/auth/domain/usecases/logout_usecase.dart';
import 'package:coloncare/features/auth/domain/usecases/register_usecase.dart';
import 'package:coloncare/features/auth/domain/usecases/reset_password_usecase.dart';
import 'package:get/get.dart';

class AuthController extends GetxController {
  AuthController({
    required this.checkAuthStatusUseCase,
    required this.loginUseCase,
    required this.logoutUseCase,
    required this.registerUseCase,
    required this.resetPasswordUseCase,
  });

  factory AuthController.fromInjector() {
    return AuthController(
      checkAuthStatusUseCase: getIt<CheckAuthStatusUseCase>(),
      loginUseCase: getIt<LoginUseCase>(),
      logoutUseCase: getIt<LogoutUseCase>(),
      registerUseCase: getIt<RegisterUseCase>(),
      resetPasswordUseCase: getIt<ResetPasswordUseCase>(),
    );
  }

  final CheckAuthStatusUseCase checkAuthStatusUseCase;
  final LoginUseCase loginUseCase;
  final LogoutUseCase logoutUseCase;
  final RegisterUseCase registerUseCase;
  final ResetPasswordUseCase resetPasswordUseCase;

  final RxBool isLoading = false.obs;
  final Rxn<app_user.User> currentUser = Rxn<app_user.User>();
  final RxnString errorMessage = RxnString();
  final RxBool passwordResetSent = false.obs;

  Future<void> checkAuthStatus() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final user = await checkAuthStatusUseCase();
      currentUser.value = user != null && user.isNotEmpty ? user : null;
    } catch (e) {
      errorMessage.value = 'Failed to check authentication status';
      currentUser.value = null;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final user = await loginUseCase(email: email, password: password);
      currentUser.value = user;
      return true;
    } catch (e) {
      errorMessage.value = _messageFromError(e);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final user = await registerUseCase(
        email: email,
        password: password,
        fullName: fullName,
      );
      currentUser.value = user;
      return true;
    } catch (e) {
      errorMessage.value = _messageFromError(e);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> resetPassword(String email) async {
    isLoading.value = true;
    errorMessage.value = null;
    passwordResetSent.value = false;
    try {
      await resetPasswordUseCase(email);
      passwordResetSent.value = true;
      return true;
    } catch (e) {
      errorMessage.value = _messageFromError(e);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> logout() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      await logoutUseCase();
      currentUser.value = null;
    } catch (e) {
      errorMessage.value = _messageFromError(e);
    } finally {
      isLoading.value = false;
    }
  }

  void clearTransientFlags() {
    passwordResetSent.value = false;
    errorMessage.value = null;
  }

  String _messageFromError(Object e) {
    final raw = e.toString();
    if (raw.startsWith('Exception: ')) return raw.substring(11);
    return raw;
  }
}
