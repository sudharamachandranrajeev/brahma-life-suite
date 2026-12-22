import 'dart:isolate';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sight_mlkit/sight_mlkit.dart';

class _Consent implements SightConsent {
  bool yes = false;
  @override
  Future<bool> given() async => yes;
  @override
  Future<void> give() async => yes = true;
  @override
  Future<void> withdraw() async => yes = false;
}

/// A picture that refuses to be worked on in the isolate called [here].
class _NotHere extends SightFrame {
  _NotHere(this.here) : super(4, 2, Uint8List(32));
  final String? here;
  @override
  SightGray toGray() =>
      Isolate.current.debugName == here ? throw StateError('on the main isolate') : super.toGray();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('google_mlkit_text_recognizer');
  // Every read here also shows that the app's own thread is left alone.
  final frame = _NotHere(Isolate.current.debugName);

  test('ML Kit is not touched before the user agrees, nor after they take it back', () async {
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method.startsWith('vision#start') ? {'text': '', 'blocks': <Object>[]} : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final consent = _Consent();
    final container = ProviderContainer(
      overrides: [mlKitSight, sightConsentProvider.overrideWithValue(consent)],
    );
    addTearDown(container.dispose);
    final reader = container.read(sightAndroidReaderProvider)!;

    await expectLater(reader.read(frame), throwsA(isA<SightConsentNeededException>()));
    expect(calls, isEmpty);

    await consent.give();
    expect((await reader.read(frame)).isEmpty, isTrue);
    expect(calls.map((c) => c.method), ['vision#startTextRecognizer', 'vision#closeTextRecognizer']);

    await consent.withdraw();
    await expectLater(reader.read(frame), throwsA(isA<SightConsentNeededException>()));
    expect(calls, hasLength(2));
  });
}
