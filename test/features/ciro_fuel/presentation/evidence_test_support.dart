import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/evidence_image.dart';
import 'package:flutter/material.dart';

/// Evidence photos never touch the network, the disk or the real cache
/// manager in a widget test. Each one becomes a box keyed by its URL.
void useOfflineEvidenceCache() {
  EvidenceImage.standIn = (url) => Container(
    key: ValueKey('evidence-url:$url'),
    height: 40,
    width: double.infinity,
    color: Colors.grey,
  );
}
