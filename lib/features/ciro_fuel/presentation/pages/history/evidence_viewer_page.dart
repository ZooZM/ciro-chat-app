import 'package:flutter/material.dart';

import '../../../domain/entities/fuel_enums.dart';
import '../../widgets/evidence_image.dart';

/// One evidence photo full screen, with pinch zoom.
class EvidenceViewerPage extends StatelessWidget {
  const EvidenceViewerPage({
    super.key,
    required this.verificationId,
    required this.step,
    required this.title,
  });

  final String verificationId;
  final CaptureStep step;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: SafeArea(
        child: InteractiveViewer(
          key: const ValueKey('evidence-zoom'),
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: EvidenceImage(
              verificationId: verificationId,
              step: step,
              height: null,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
