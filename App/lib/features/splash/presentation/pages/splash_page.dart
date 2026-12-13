import 'package:coloncare/core/constants/assets_manager.dart';
import 'package:coloncare/core/widgets/brand_health_icon.dart';
import 'package:coloncare/core/navigation/app_router.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final authController = Get.find<AuthController>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await authController.checkAuthStatus();
      final route =
          authController.currentUser.value == null ? AppRouter.login : AppRouter.navbar;
      if (context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil(route, (route) => false);
      }
    });
    return const _SplashContent();
  }
}

class _SplashContent extends StatelessWidget {
  const _SplashContent();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: BrandHealthIcon(
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            Lottie.asset(
              AssetsManager.splashAnimated,
              width: double.infinity,
              fit: BoxFit.contain,
              repeat: true,
            ),
            const Text(
              'Loading...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}