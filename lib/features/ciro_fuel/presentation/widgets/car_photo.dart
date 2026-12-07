import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/url_utils.dart';
import 'fuel_style.dart';

/// A car photo through `CachedNetworkImage`, or a car icon when there is none.
/// [size] is the width; [height] defaults to it (a square).
class CarPhoto extends StatelessWidget {
  const CarPhoto({
    super.key,
    this.url,
    this.size = 56,
    this.height,
    this.radius = 12,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final double size;
  final double? height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final resolved = UrlUtils.resolveMediaUrl(url);
    final h = height ?? size;
    final placeholder = Container(
      width: size,
      height: h,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF5F8FA), Color(0xFFE9EFF3)],
        ),
      ),
      child: Icon(
        Icons.directions_car_outlined,
        size: (h < size ? h : size) * 0.5,
        color: FuelColors.primary,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: resolved.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: resolved,
              width: size,
              height: h,
              fit: fit,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
