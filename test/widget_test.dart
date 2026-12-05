import 'package:flutter_test/flutter_test.dart';

import 'package:minimal_player/src/song.dart';
import 'package:minimal_player/src/ui/widgets.dart';

void main() {
  test('Song.fromPath separa artista y título', () {
    final song = Song.fromPath('/music/Los Bravos - Mi canción.mp3');
    expect(song.artist, 'Los Bravos');
    expect(song.title, 'Mi canción');
  });

  test('Song.fromPath usa el nombre del archivo si no hay artista', () {
    final song = Song.fromPath('/music/Tema instrumental.flac');
    expect(song.title, 'Tema instrumental');
    expect(song.artist, 'Artista desconocido');
  });

  test('formatDuration muestra minutos y segundos', () {
    expect(formatDuration(const Duration(seconds: 65)), '01:05');
  });
}
