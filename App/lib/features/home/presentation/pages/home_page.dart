import 'dart:async';
import 'package:coloncare/core/constants/assets_manager.dart';
import 'package:coloncare/core/services/performance_baseline_service.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:coloncare/features/health_check/blocs/health_check_bloc.dart';
import 'package:coloncare/features/health_check/presentation/controllers/health_check_controller.dart';
import 'package:coloncare/features/health_check/presentation/widgets/health_check_dialog.dart';
import 'package:coloncare/features/home/presentation/widgets/home_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _HomePageContent();
  }
}

class _HomePageContent extends StatefulWidget {
  const _HomePageContent();

  @override
  State<_HomePageContent> createState() => _HomePageContentState();
}

class _HomePageContentState extends State<_HomePageContent> {
  bool _dialogIsOpen = false;
  final AuthController _authController = Get.find<AuthController>();
  late final HealthCheckController _healthCheckController;
  late final Worker _healthCheckWorker;

  @override
  void initState() {
    super.initState();
    _healthCheckController = Get.put(HealthCheckController(), tag: 'home_health_check');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PerformanceBaselineService.markFirstMeaningfulRender('home_page');
    });

    // Initialize health check ONLY - NO motivational messages
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _healthCheckController.checkForQuestions();
      }
    });

    _healthCheckWorker = ever<HealthCheckState>(
      _healthCheckController.currentState,
      (state) {
        if (!mounted) return;
        if (state is QuestionsReady ||
            state is QuestionsCompleted ||
            (state is HealthCheckCompleted && state.showDoctorCall)) {
          Future.delayed(const Duration(milliseconds: 100), () {
            if (!mounted || _dialogIsOpen) return;
            if (!context.mounted) return;
            _showAppropriateDialog(state, context);
          });
        } else if (state is QuestionsNotNeeded ||
            (state is HealthCheckCompleted && !state.showDoctorCall)) {
          if (_dialogIsOpen && Navigator.canPop(context)) {
            Navigator.pop(context);
            _dialogIsOpen = false;
          }
        }
      },
    );
  }

  void _showAppropriateDialog(HealthCheckState state, BuildContext context) {
    if (_dialogIsOpen) return;

    _dialogIsOpen = true;

    // Determine if dialog can be dismissed
    bool barrierDismissible = false;
    if (state is HealthCheckCompleted && !state.showDoctorCall) {
      barrierDismissible = true; // Allow closing when check is complete without doctor call
    }

    showDialog(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (context) {
        return PopScope(
          canPop: barrierDismissible,
          child: AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: HealthCheckDialog(controller: _healthCheckController),
            ),
          ),
        );
      },
    ).then((_) {
      _dialogIsOpen = false;

      // If questions were completed, save results
      if (state is QuestionsCompleted && context.mounted) {
        _healthCheckController.completeHealthCheck();
      }
    });
  }

  @override
  void dispose() {
    _healthCheckWorker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Image(
              image: const AssetImage(AssetsManager.appLogo),
              fit: BoxFit.contain,
              height: 50,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                ),
                child: CircleAvatar(
                  backgroundColor:
                  Theme.of(context).primaryColor.withOpacity(0.1),
                  child: ClipOval(
                    child: SvgPicture.network(
                      AssetsManager.avatarUrl,
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            )
          ],
        ),
        body: Obx(() {
          if (_authController.isLoading.value) {
            return const Center(child: CircularProgressIndicator());
          }
          final user = _authController.currentUser.value;
          if (user == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return HomeContent(user: user);
        }),
      );
  }
}