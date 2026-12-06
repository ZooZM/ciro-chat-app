import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Placeholder until the real home lands (Phase 3.6 and 4.1).
class FuelHomePage extends StatelessWidget {
  const FuelHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('fuel.common.title'.tr())),
      body: const SizedBox.shrink(),
    );
  }
}
