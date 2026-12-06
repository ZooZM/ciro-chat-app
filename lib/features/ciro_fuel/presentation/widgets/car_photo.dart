import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/url_utils.dart';

/// A car photo through `CachedNetworkImage`, or a car icon when there is none.
class CarPhoto extends StatelessWidget {
  const CarPhoto({super.key, this.url, this.size = 56, this.radius = 12});

  final String? url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final resolved = UrlUtils.resolveMediaUrl(url);
    final placeholder = Container(
      width: size,
      height: size,
      color: AppColors.primaryLight,
      child: Icon(Icons.directions_car_outlined,
          size: size * 0.5, color: AppColors.primary),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: resolved.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: resolved,
              width: size,
              height: size,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
