import 'dart:ui';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

void main() {
  test('fromRecognizedText flattens blocks into lines with boxes', () {
    const rect = Rect.fromLTWH(10, 20, 100, 30);
    final recognized = RecognizedText(
      text: 'ODO 152340 km\nDTE 80 km',
      blocks: [
        TextBlock(
          text: 'ODO 152340 km\nDTE 80 km',
          lines: [
            TextLine(
              text: 'ODO 152340 km',
              elements: [
                TextElement(
                  text: 'ODO',
                  boundingBox: const Rect.fromLTWH(10, 20, 30, 30),
                  recognizedLanguages: const ['en'],
                  cornerPoints: const [],
                  symbols: const [],
                  confidence: 0.9,
                  angle: 0,
                ),
              ],
              boundingBox: rect,
              recognizedLanguages: const ['en'],
              cornerPoints: const [],
              confidence: 0.9,
              angle: 0,
            ),
            TextLine(
              text: 'DTE 80 km',
              elements: const [],
              boundingBox: const Rect.fromLTWH(10, 60, 100, 30),
              recognizedLanguages: const ['en'],
              cornerPoints: const [],
              confidence: 0.9,
              angle: 0,
            ),
          ],
          boundingBox: const Rect.fromLTWH(10, 20, 100, 70),
          recognizedLanguages: const ['en'],
          cornerPoints: const [],
        ),
      ],
    );
    final snap = OcrSnapshot.fromRecognizedText(recognized);
    expect(snap.lines, hasLength(2));
    expect(snap.text, 'ODO 152340 km\nDTE 80 km');
    expect(snap.lines.first.box, const IntRect(10, 20, 110, 50));
    expect(snap.lines.first.elements.single.text, 'ODO');
  });

  test('json round trip keeps text and boxes', () {
    const snap = OcrSnapshot([
      OcrLine('SALE 104.20', IntRect(0, 0, 100, 20), [
        OcrElement('SALE', IntRect(0, 0, 40, 20)),
        OcrElement('104.20', IntRect(45, 0, 100, 20)),
      ]),
      OcrLine('LITRES 44.72', IntRect(0, 30, 100, 50)),
    ]);
    expect(OcrSnapshot.fromJson(snap.toJson()), snap);
  });

  test('within drops lines whose centre is outside the crop', () {
    const snap = OcrSnapshot([
      OcrLine('in', IntRect(10, 10, 50, 30)),
      OcrLine('out', IntRect(300, 10, 340, 30)),
    ]);
    final kept = snap.within(const IntRect(0, 0, 200, 100));
    expect(kept.lines.map((l) => l.text), ['in']);
  });

  test('empty snapshot has empty text', () {
    expect(OcrSnapshot.empty.text, '');
  });
}
