import 'package:flutter/material.dart';

class AppTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obscureText;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  /// Light surfaces (e.g. white card) vs glass-on-gradient auth screens.
  final bool useLightStyle;
  final TextInputAction? textInputAction;
  final void Function(String)? onFieldSubmitted;

  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.suffixIcon,
    this.useLightStyle = false,
    this.textInputAction,
    this.onFieldSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelColor = useLightStyle
        ? scheme.onSurface.withValues(alpha: 0.88)
        : Colors.white.withValues(alpha: 0.90);
    final fieldFg = useLightStyle ? scheme.onSurface : Colors.white;
    final hintColor = useLightStyle
        ? scheme.onSurfaceVariant
        : Colors.white.withValues(alpha: 0.38);
    final fill = useLightStyle
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
        : Colors.white.withValues(alpha: 0.09);
    final borderIdle = useLightStyle
        ? scheme.outlineVariant
        : Colors.white.withValues(alpha: 0.16);
    final focusColor = useLightStyle ? scheme.primary : const Color(0xFF81D4FA);
    final iconColor =
        useLightStyle ? scheme.onSurfaceVariant : Colors.white70;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: labelColor,
            letterSpacing: 0.1,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          textInputAction: textInputAction,
          onFieldSubmitted: onFieldSubmitted,
          style: TextStyle(color: fieldFg, fontSize: 16.2),
          cursorColor: focusColor,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: hintColor),
            filled: true,
            fillColor: fill,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: borderIdle,
                width: 1.1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: focusColor,
                width: 1.9,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide:
                  const BorderSide(color: Color(0xFFEF5350), width: 1.6),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide:
                  const BorderSide(color: Color(0xFFE53935), width: 2.0),
            ),
            suffixIcon: suffixIcon != null
                ? Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: IconTheme(
                      data: IconThemeData(color: iconColor, size: 22),
                      child: suffixIcon!,
                    ),
                  )
                : null,
            suffixIconConstraints:
                const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ),
      ],
    );
  }
}