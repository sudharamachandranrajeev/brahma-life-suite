/// Google ML Kit as brahma_core's text reader on Android.
///
/// Add [mlKitSight] to the app's `ProviderScope` overrides. That is all there
/// is here on purpose: the reading itself is private, so it can only be
/// reached through core's gate, which asks for the user's stored agreement
/// before every read.
library;

import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Gives core the ML Kit reader. It changes nothing outside Android.
final Override mlKitSight = sightAndroidReaderProvider.overrideWith(
  (ref) => MlKitSightReader(consent: () => ref.read(sightConsentProvider).given(), recognise: _recognise),
);

/// ML Kit's on-device Latin text model (bundled; no download).
Future<SightText> _recognise(SightFrame frame) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(
      InputImage.fromBytes(
        bytes: await _nv21(frame),
        metadata: InputImageMetadata(
          size: ui.Size(frame.width.toDouble(), frame.height.toDouble()),
          rotation: InputImageRotation.rotation0deg,
          format: InputImageFormat.nv21,
          bytesPerRow: frame.width,
        ),
      ),
    );
    final lines = [
      for (final block in result.blocks)
        for (final line in block.lines)
          if (line.elements.isNotEmpty) line.elements,
    ];
    return SightText(
      [
        for (final (n, elements) in lines.indexed)
          SightLine([
            for (final e in elements)
              SightWord(
                e.text,
                line: n,
                left: e.boundingBox.left,
                top: e.boundingBox.top,
                right: e.boundingBox.right,
                bottom: e.boundingBox.bottom,
                confidence: e.confidence,
              ),
          ]),
      ],
      width: frame.width,
      height: frame.height,
    );
  } finally {
    await recognizer.close();
  }
}

/// In an isolate of its own, so that the app's touches do not wait for it.
Future<Uint8List> _nv21(SightFrame frame) => Isolate.run(() => frame.toGray().toNv21());
