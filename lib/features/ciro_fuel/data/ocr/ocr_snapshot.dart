import 'dart:ui' show Rect;

import 'package:equatable/equatable.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Integer rectangle (left/top inclusive, right/bottom exclusive).
class IntRect extends Equatable {
  const IntRect(this.left, this.top, this.right, this.bottom);

  const IntRect.fromLTWH(int left, int top, int width, int height)
    : this(left, top, left + width, top + height);

  factory IntRect.fromRect(Rect r) =>
      IntRect(r.left.round(), r.top.round(), r.right.round(), r.bottom.round());

  factory IntRect.fromJson(Map<String, dynamic> json) => IntRect(
    (json['l'] as num).toInt(),
    (json['t'] as num).toInt(),
    (json['r'] as num).toInt(),
    (json['b'] as num).toInt(),
  );

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  bool containsPoint(double x, double y) =>
      x >= left && x < right && y >= top && y < bottom;

  Map<String, dynamic> toJson() => {
    'l': left,
    't': top,
    'r': right,
    'b': bottom,
  };

  @override
  List<Object?> get props => [left, top, right, bottom];

  @override
  String toString() => 'IntRect($left, $top, $right, $bottom)';
}

class OcrElement extends Equatable {
  const OcrElement(this.text, this.box);

  factory OcrElement.fromJson(Map<String, dynamic> json) => OcrElement(
    json['text'] as String,
    IntRect.fromJson(json['box'] as Map<String, dynamic>),
  );

  final String text;
  final IntRect box;

  Map<String, dynamic> toJson() => {'text': text, 'box': box.toJson()};

  @override
  List<Object?> get props => [text, box];
}

class OcrLine extends Equatable {
  const OcrLine(this.text, this.box, [this.elements = const []]);

  factory OcrLine.fromJson(Map<String, dynamic> json) => OcrLine(
    json['text'] as String,
    IntRect.fromJson(json['box'] as Map<String, dynamic>),
    [
      for (final e in (json['elements'] as List<dynamic>? ?? const []))
        OcrElement.fromJson(e as Map<String, dynamic>),
    ],
  );

  final String text;
  final IntRect box;
  final List<OcrElement> elements;

  Map<String, dynamic> toJson() => {
    'text': text,
    'box': box.toJson(),
    if (elements.isNotEmpty) 'elements': [for (final e in elements) e.toJson()],
  };

  @override
  List<Object?> get props => [text, box, elements];
}

/// Text recognised in one crop. Boxes are in the (upright) crop's own pixel
/// coordinates. Parsers only ever see this type, never ML Kit's.
class OcrSnapshot extends Equatable {
  const OcrSnapshot(this.lines);

  /// The only place ML Kit's types are mapped.
  factory OcrSnapshot.fromRecognizedText(RecognizedText recognized) {
    final lines = <OcrLine>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        lines.add(
          OcrLine(line.text, IntRect.fromRect(line.boundingBox), [
            for (final el in line.elements)
              OcrElement(el.text, IntRect.fromRect(el.boundingBox)),
          ]),
        );
      }
    }
    return OcrSnapshot(lines);
  }

  factory OcrSnapshot.fromJson(Map<String, dynamic> json) => OcrSnapshot([
    for (final l in (json['lines'] as List<dynamic>? ?? const []))
      OcrLine.fromJson(l as Map<String, dynamic>),
  ]);

  static const OcrSnapshot empty = OcrSnapshot([]);

  final List<OcrLine> lines;

  /// Line texts joined with `\n`.
  String get text => lines.map((l) => l.text).join('\n');

  /// Keeps only lines whose centre falls inside [crop] (safety net, R6).
  OcrSnapshot within(IntRect crop) => OcrSnapshot([
    for (final l in lines)
      if (crop.containsPoint(l.box.centerX, l.box.centerY)) l,
  ]);

  Map<String, dynamic> toJson() => {
    'lines': [for (final l in lines) l.toJson()],
  };

  @override
  List<Object?> get props => [lines];
}
