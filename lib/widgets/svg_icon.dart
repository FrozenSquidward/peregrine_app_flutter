/**
 * SVG 图标组件：对 flutter_svg 的轻量封装。
 * 对应 HarmonyOS 的 Image($r('app.media.ic_xxx')).fillColor()
 */

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 快速加载 assets/icons/ 下的 SVG
class SvgIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;

  const SvgIcon({
    super.key,
    required this.name,
    this.size = 20,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/$name',
      width: size,
      height: size,
      colorFilter: color != null ? ColorFilter.mode(color!, BlendMode.srcIn) : null,
    );
  }
}
