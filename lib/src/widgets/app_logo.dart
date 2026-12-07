import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:vector_graphics/vector_graphics_compat.dart'
    show RenderingStrategy;

class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    required this.size,
    this.excludeFromSemantics = false,
  });

  final double size;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/app-icon-small.svg',
        width: size,
        height: size,
        excludeFromSemantics: excludeFromSemantics,
        // Render this small SVG offscreen to smooth its edges on Linux OpenGL.
        renderingStrategy: RenderingStrategy.raster,
      );
}
