import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_player/src/media_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('minimal_player/media');

  void mock(Future<Object?> Function(MethodCall) handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);

  test('queryAudio devuelve null si falta el permiso', () async {
    mock((_) async => throw PlatformException(code: 'NO_PERMISSION'));
    expect(await MediaStoreService().queryAudio(), isNull);
  });

  test('queryAudio devuelve lista vacía si no hay canciones', () async {
    mock((_) async => <Object?>[]);
    expect(await MediaStoreService().queryAudio(), isEmpty);
  });
}
