import 'package:coloncare/core/navigation/app_router.dart';
import 'package:coloncare/core/utils/app_haptics.dart';
import 'package:coloncare/core/themes/app_motion.dart';
import 'package:coloncare/core/themes/app_spacing.dart';
import 'package:coloncare/core/themes/app_theme.dart';
import 'package:coloncare/core/utils/validators.dart';
import 'package:coloncare/core/widgets/app_surface_card.dart';
import 'package:coloncare/core/widgets/app_text_field.dart';
import 'package:coloncare/core/widgets/brand_health_icon.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Email/password sign-in and registration with soft tab + form motion.
class EmailAuthPage extends StatefulWidget {
  const EmailAuthPage({super.key, this.startWithRegister = false});

  final bool startWithRegister;

  @override
  State<EmailAuthPage> createState() => _EmailAuthPageState();
}

class _EmailAuthPageState extends State<EmailAuthPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  late final TextEditingController _password;
  late final TextEditingController _name;
  late final AuthController _auth;
  late bool _registerMode;
  bool _obscurePassword = true;

  late final AnimationController _entrance;
  late final Animation<double> _entranceOpacity;
  late final Animation<Offset> _entranceSlide;

  static const _bg = Color(0xFFF1F5F9);

  @override
  void initState() {
    super.initState();
    _registerMode = widget.startWithRegister;
    _email = TextEditingController();
    _password = TextEditingController();
    _name = TextEditingController();
    _auth = Get.find<AuthController>();

    _entrance = AnimationController(
      vsync: this,
      duration: AppMotion.entrance,
    );
    _entranceOpacity = CurvedAnimation(
      parent: _entrance,
      curve: AppMotion.easeOutSoft,
    );
    _entranceSlide = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entrance,
      curve: AppMotion.soft,
    ));
    _entrance.forward();
  }

  @override
  void dispose() {
    _entrance.dispose();
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final email = _email.text.trim();
    final password = _password.text;

    FocusScope.of(context).unfocus();

    final ok = _registerMode
        ? await _auth.register(
            email: email,
            password: password,
            fullName: _name.text.trim(),
          )
        : await _auth.login(email: email, password: password);

    if (!mounted) return;

    if (ok) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRouter.navbar,
        (route) => false,
      );
      return;
    }

    final err = _auth.errorMessage.value;
    if (err != null && err.isNotEmpty) {
      final scheme = Theme.of(context).colorScheme;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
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
  }

  void _applyMode(bool register) {
    if (_registerMode == register) return;
    AppHaptics.selection();
    setState(() => _registerMode = register);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: _bg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: FadeTransition(
              opacity: _entranceOpacity,
              child: SlideTransition(
                position: _entranceSlide,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.lg,
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer
                                  .withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: BrandHealthIcon(
                                size: 28,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Colon Care',
                                  style: textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                AnimatedSwitcher(
                                  duration: AppMotion.authTab,
                                  switchInCurve: AppMotion.soft,
                                  switchOutCurve: AppMotion.soft,
                                  transitionBuilder: (child, animation) {
                                    final t = CurvedAnimation(
                                      parent: animation,
                                      curve: AppMotion.easeOutSoft,
                                      reverseCurve: AppMotion.easeInSoft,
                                    );
                                    return FadeTransition(
                                      opacity: t,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(0, 0.06),
                                          end: Offset.zero,
                                        ).animate(t),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: Text(
                                    _registerMode
                                        ? 'Create an account to continue'
                                        : 'Sign in to pick up where you left off',
                                    key: ValueKey(_registerMode),
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _AuthModePillBar(
                        registerMode: _registerMode,
                        onChanged: _applyMode,
                        scheme: scheme,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AnimatedSwitcher(
                        duration: AppMotion.authTab,
                        switchInCurve: AppMotion.soft,
                        switchOutCurve: AppMotion.soft,
                        transitionBuilder: (child, animation) {
                          final t = CurvedAnimation(
                            parent: animation,
                            curve: AppMotion.easeOutSoft,
                            reverseCurve: AppMotion.easeInSoft,
                          );
                          return FadeTransition(
                            opacity: t,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.05),
                                end: Offset.zero,
                              ).animate(t),
                              child: child,
                            ),
                          );
                        },
                        child: Text(
                          _registerMode
                              ? 'We’ll use this to personalize reminders and tips.'
                              : 'Use the email and password for your account.',
                          key: ValueKey('hint_$_registerMode'),
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppSurfaceCard(
                        padding: const EdgeInsets.all(AppSpacing.md + 2),
                        radius: AppSpacing.radiusLg,
                        child: AnimatedSwitcher(
                          duration: AppMotion.authForm,
                          switchInCurve: AppMotion.authFormEase,
                          switchOutCurve: AppMotion.authFormEase,
                          layoutBuilder:
                              (currentChild, previousChildren) {
                            return Stack(
                              alignment: Alignment.topCenter,
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                ...previousChildren,
                                if (currentChild != null) currentChild,
                              ],
                            );
                          },
                          transitionBuilder: (child, animation) {
                            final curved = CurvedAnimation(
                              parent: animation,
                              curve: AppMotion.authFormEase,
                              reverseCurve: AppMotion.authFormEase,
                            );
                            final incoming = RepaintBoundary(
                              child: FadeTransition(
                                opacity: curved,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.028),
                                    end: Offset.zero,
                                  ).animate(curved),
                                  child: ScaleTransition(
                                    scale: Tween<double>(
                                      begin: 0.994,
                                      end: 1,
                                    ).animate(curved),
                                    alignment: Alignment.topCenter,
                                    child: child,
                                  ),
                                ),
                              ),
                            );
                            return incoming;
                          },
                          child: KeyedSubtree(
                            key: ValueKey<bool>(_registerMode),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedCrossFade(
                                    firstChild: const SizedBox(
                                      width: double.infinity,
                                    ),
                                    secondChild: Column(
                                      children: [
                                        AppTextField(
                                          controller: _name,
                                          label: 'Full name',
                                          hint: 'Your name',
                                          useLightStyle: true,
                                          validator: Validators.validateFullName,
                                          textInputAction: TextInputAction.next,
                                        ),
                                        const SizedBox(
                                          height: AppSpacing.md,
                                        ),
                                      ],
                                    ),
                                    crossFadeState: _registerMode
                                        ? CrossFadeState.showSecond
                                        : CrossFadeState.showFirst,
                                    duration: AppMotion.authForm,
                                    firstCurve: AppMotion.authFormEase,
                                    secondCurve: AppMotion.authFormEase,
                                    sizeCurve: AppMotion.authFormEase,
                                  ),
                                  AppTextField(
                                    controller: _email,
                                    label: 'Email',
                                    hint: 'you@example.com',
                                    keyboardType: TextInputType.emailAddress,
                                    useLightStyle: true,
                                    validator: Validators.validateEmail,
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  AppTextField(
                                    controller: _password,
                                    label: 'Password',
                                    hint: _registerMode
                                        ? '8+ characters, letters and numbers'
                                        : 'Your password',
                                    obscureText: _obscurePassword,
                                    useLightStyle: true,
                                    validator: (v) =>
                                        Validators.validatePassword(
                                      v,
                                      register: _registerMode,
                                    ),
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submit(),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Show password'
                                          : 'Hide password',
                                      onPressed: () {
                                        setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        );
                                      },
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  if (!_registerMode) ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: () {
                                          AppHaptics.light();
                                          Navigator.pushNamed(
                                            context,
                                            AppRouter.resetPassword,
                                          );
                                        },
                                        child: const Text('Forgot password?'),
                                      ),
                                    ),
                                  ] else
                                    const SizedBox(height: AppSpacing.xs),
                                  const SizedBox(height: AppSpacing.md),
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
                                        minimumSize:
                                            const Size.fromHeight(52),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: AnimatedSwitcher(
                                        duration: AppMotion.quick,
                                        switchInCurve: AppMotion.easeOutSoft,
                                        switchOutCurve: AppMotion.easeInSoft,
                                        child: busy
                                            ? SizedBox(
                                                key: const ValueKey('busy'),
                                                height: 22,
                                                width: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: scheme.onPrimary,
                                                ),
                                              )
                                            : Text(
                                                _registerMode
                                                    ? 'Create account'
                                                    : 'Sign in',
                                                key: const ValueKey('label'),
                                                style: textTheme.titleSmall
                                                    ?.copyWith(
                                                  color: scheme.onPrimary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              'Encrypted · We never sell your health data',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Auth sign-in / register pill — tuned sizes + layered shadows.
class _AuthModePillBar extends StatelessWidget {
  const _AuthModePillBar({
    required this.registerMode,
    required this.onChanged,
    required this.scheme,
  });

  final bool registerMode;
  final ValueChanged<bool> onChanged;
  final ColorScheme scheme;

  /// Outer chrome corner radius.
  static const double _outerR = 30;

  /// Sliding thumb corner radius (slightly less than half height for a smooth capsule).
  static const double _thumbR = 22;

  /// Inset from outer edge to thumb / hit areas (symmetric).
  static const double _gutter = 5;

  /// Thumb vertical size — ~48pt effective touch target with gutters.
  static const double _thumbH = 48;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final outerW = c.maxWidth;
        final innerW = outerW - _gutter * 2;
        final segmentW = innerW / 2;
        final barH = _gutter * 2 + _thumbH;

        return Container(
          width: double.infinity,
          height: barH,
          padding: const EdgeInsets.all(_gutter),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_outerR),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                scheme.surface,
                scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              ],
            ),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.55),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.07),
                blurRadius: 28,
                offset: const Offset(0, 14),
                spreadRadius: -10,
              ),
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: AppColors.primaryBlue.withValues(alpha: 0.09),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -6,
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
                AnimatedPositioned(
                  duration: AppMotion.authTab,
                  curve: AppMotion.soft,
                  left: registerMode ? segmentW : 0,
                  top: 0,
                  width: segmentW,
                  height: _thumbH,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_thumbR),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primaryBlue,
                          AppColors.primaryBlueDark,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryBlue.withValues(alpha: 0.42),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                          spreadRadius: -3,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                          spreadRadius: -2,
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.22),
                          blurRadius: 0,
                          offset: const Offset(0, -1),
                          spreadRadius: 0,
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _PillTapLabel(
                        selected: !registerMode,
                        label: 'Sign in',
                        onTap: () => onChanged(false),
                        scheme: scheme,
                        height: _thumbH,
                        radius: _thumbR,
                      ),
                    ),
                    Expanded(
                      child: _PillTapLabel(
                        selected: registerMode,
                        label: 'Create account',
                        onTap: () => onChanged(true),
                        scheme: scheme,
                        height: _thumbH,
                        radius: _thumbR,
                      ),
                    ),
                  ],
                ),
              ],
            ),
        );
      },
    );
  }
}

class _PillTapLabel extends StatelessWidget {
  const _PillTapLabel({
    required this.selected,
    required this.label,
    required this.onTap,
    required this.scheme,
    required this.height,
    required this.radius,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        splashColor: AppColors.primaryBlue.withValues(alpha: 0.14),
        highlightColor: AppColors.primaryBlue.withValues(alpha: 0.07),
        child: SizedBox(
          height: height,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: AnimatedDefaultTextStyle(
                  duration: AppMotion.authTab,
                  curve: AppMotion.soft,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    height: 1.15,
                    letterSpacing: 0.03,
                    fontFamily: 'DM',
                    shadows: selected
                        ? [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                    color: selected
                        ? Colors.white
                        : scheme.onSurfaceVariant.withValues(alpha: 0.86),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
