import 'package:coloncare/core/constants/assets_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Brand mark from [AssetsManager.healthBrandIcon], tinted with the theme primary (or [color]).
class BrandHealthIcon extends StatelessWidget {
  const BrandHealthIcon({
    super.key,
    this.size = 28,
    this.color,
    this.fit = BoxFit.contain,
  });

  final double size;
  final Color? color;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        AssetsManager.healthBrandIcon,
        fit: fit,
        colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
      ),
    );
  }
}
