import 'package:coloncare/core/navigation/app_router.dart';
import 'package:coloncare/core/utils/app_haptics.dart';
import 'package:coloncare/core/themes/app_spacing.dart';
import 'package:coloncare/core/utils/validators.dart';
import 'package:coloncare/core/widgets/app_text_field.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ResetPasswordForm extends StatefulWidget {
  const ResetPasswordForm({super.key});

  @override
  State<ResetPasswordForm> createState() => _ResetPasswordFormState();
}

class _ResetPasswordFormState extends State<ResetPasswordForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController();
    _auth = Get.find<AuthController>();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    FocusScope.of(context).unfocus();

    final ok = await _auth.resetPassword(_email.text.trim());
    if (!mounted) return;

    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    if (ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Check your inbox for a reset link.',
            style: TextStyle(color: scheme.onInverseSurface),
          ),
          backgroundColor: scheme.inverseSurface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        ),
      );
      _auth.clearTransientFlags();
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRouter.login,
        (route) => false,
      );
      return;
    }

    final err = _auth.errorMessage.value;
    if (err != null && err.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(err, style: TextStyle(color: scheme.onError)),
          backgroundColor: scheme.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        ),
      );
    }
    _auth.clearTransientFlags();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _email,
            label: 'Email',
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            useLightStyle: true,
            validator: Validators.validateEmail,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Obx(() {
            final busy = _auth.isLoading.value;
            return FilledButton(
              onPressed: busy
                  ? null
                  : () {
                      AppHaptics.medium();
                      _submit();
                    },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: busy
                    ? SizedBox(
                        key: const ValueKey('b'),
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(
                        'Send reset link',
                        key: const ValueKey('t'),
                        style: textTheme.titleSmall?.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            );
          }),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: TextButton(
              onPressed: () {
                AppHaptics.light();
                Navigator.of(context).maybePop();
              },
              child: const Text('Back to sign in'),
            ),
          ),
        ],
      ),
    );
  }
}
