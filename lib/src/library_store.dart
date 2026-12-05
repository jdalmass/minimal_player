import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';
import 'song.dart';

/// Persiste la biblioteca, la carpeta elegida y la URL de actualización.
class LibraryStore {
  LibraryStore(this._prefs);

  static const _pathsKey = 'song_paths';
  static const _songsKey = 'song_entries';

  final SharedPreferences _prefs;

  /// Carga la biblioteca conservando título, artista, álbum y carpeta.
  List<Song> loadSongs() {
    final raw = _prefs.getString(_songsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(
              (map) => Song(
                path: map['path'] as String? ?? '',
                title: map['title'] as String? ?? '',
                artist: map['artist'] as String? ?? '',
                album: map['album'] as String? ?? '',
                folder: map['folder'] as String? ?? '',
                artUri: map['artUri'] as String? ?? '',
                lyricsPath: map['lyricsPath'] as String? ?? '',
                filePath: map['filePath'] as String? ?? '',
              ),
            )
            .where((song) => song.path.isNotEmpty)
            .toList();
      } catch (_) {
        // Si el JSON se corrompió, se usa el formato antiguo de rutas.
      }
    }
    return load().map(Song.fromPath).toList();
  }

  /// Solo rutas (formato antiguo).
  List<String> load() => _prefs.getStringList(_pathsKey) ?? <String>[];

  Future<void> _saveSongs(List<Song> songs) async {
    await _prefs.setString(
      _songsKey,
      jsonEncode(
        songs
            .map(
              (song) => <String, dynamic>{
                'path': song.path,
                'title': song.title,
                'artist': song.artist,
                'album': song.album,
                'folder': song.folder,
                'artUri': song.artUri,
                'lyricsPath': song.lyricsPath,
                'filePath': song.filePath,
              },
            )
            .toList(),
      ),
    );
    await _prefs.setStringList(
      _pathsKey,
      songs.map((song) => song.path).toList(),
    );
  }

  /// Añade canciones nuevas evitando duplicados y actualiza su metadata.
  Future<List<Song>> addSongs(Iterable<Song> songs) async {
    final all = loadSongs();
    final index = <String, int>{for (var i = 0; i < all.length; i++) all[i].path: i};
    for (final song in songs) {
      if (song.path.isEmpty) continue;
      final existing = index[song.path];
      if (existing == null) {
        index[song.path] = all.length;
        all.add(song);
      } else {
        all[existing] = song;
      }
    }
    await _saveSongs(all);
    return all;
  }

  Future<List<Song>> add(Iterable<String> paths) =>
      addSongs(paths.map(Song.fromPath));

  bool _inFolder(Song song, String folder) {
    final source = song.filePath.isNotEmpty ? song.filePath : song.path;
    final normalized = source.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final parent = slash < 0 ? '' : normalized.substring(0, slash);
    return parent == folder ||
        parent.startsWith('$folder/') ||
        song.folder == folder ||
        song.folder.startsWith('$folder/');
  }

  /// Sincroniza la carpeta elegida: añade canciones nuevas y quita las que ya
  /// no están, conservando las etiquetas editadas por el usuario.
  Future<List<Song>> syncFolder(String folder, Iterable<Song> foundSongs) async {
    final all = loadSongs();
    final found = foundSongs.toList();
    final wantedIds = found.map((song) => song.id).toSet();
    all.removeWhere(
      (song) => _inFolder(song, folder) && !wantedIds.contains(song.id),
    );

    final index = <String, int>{for (var i = 0; i < all.length; i++) all[i].path: i};
    for (final song in found) {
      final existingIndex = index[song.path];
      if (existingIndex == null) {
        index[song.path] = all.length;
        all.add(song);
        continue;
      }
      final existing = all[existingIndex];
      all[existingIndex] = existing.copyWith(
        folder: song.folder.isEmpty ? existing.folder : song.folder,
        artUri: song.artUri.isEmpty ? existing.artUri : song.artUri,
        filePath: song.filePath.isEmpty ? existing.filePath : song.filePath,
      );
    }
    await _saveSongs(all);
    return all;
  }

  /// Reemplaza una canción (por ejemplo después de editar sus etiquetas).
  Future<void> updateSong(Song song) async {
    final all = loadSongs();
    final index = all.indexWhere((item) => item.path == song.path);
    if (index < 0) return;
    all[index] = song;
    await _saveSongs(all);
  }

  Future<void> remove(String id) async {
    final all = loadSongs()..removeWhere((song) => song.path == id);
    await _saveSongs(all);
  }

  Future<void> clear() => _saveSongs(<Song>[]);

  String? loadFolder() => _prefs.getString(folderKey);

  Future<void> saveFolder(String? path) async {
    if (path == null) {
      await _prefs.remove(folderKey);
    } else {
      await _prefs.setString(folderKey, path);
    }
  }

  String? loadUpdateUrl() => _prefs.getString(updateUrlKey);

  Future<void> saveUpdateUrl(String url) => _prefs.setString(updateUrlKey, url);

  bool loadEqualizerEnabled() => _prefs.getBool(equalizerEnabledKey) ?? false;

  Future<void> saveEqualizerEnabled(bool enabled) =>
      _prefs.setBool(equalizerEnabledKey, enabled);

  List<double> loadEqualizerGains() {
    final raw = _prefs.getString(equalizerGainsKey);
    if (raw == null) return List<double>.filled(5, 0);
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((value) => (value as num).toDouble()).toList();
    } catch (_) {
      return List<double>.filled(5, 0);
    }
  }

  Future<void> saveEqualizerGains(List<double> gains) =>
      _prefs.setString(equalizerGainsKey, jsonEncode(gains));

  double loadAmplifierGain() => _prefs.getDouble(amplifierGainKey) ?? 0;

  Future<void> saveAmplifierGain(double gain) =>
      _prefs.setDouble(amplifierGainKey, gain);

  /// Ruta de letras elegida manualmente para una canción.
  String? loadLyricsPath(String songPath) {
    final raw = _prefs.getString(lyricsPathsKey);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map<String, dynamic>)[songPath] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLyricsPath(String songPath, String path) async {
    Map<String, dynamic> map = {};
    final raw = _prefs.getString(lyricsPathsKey);
    if (raw != null) {
      try {
        map = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    map[songPath] = path;
    await _prefs.setString(lyricsPathsKey, jsonEncode(map));
  }

  static const lyricsPathsKey = 'lyrics_paths';

  /// Letra ya descargada/guardada para una canción (funciona sin conexión).
  String? loadLyricsText(String songId) {
    final raw = _prefs.getString(lyricsTextsKey);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map<String, dynamic>)[songId] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLyricsText(String songId, String text) async {
    Map<String, dynamic> map = {};
    final raw = _prefs.getString(lyricsTextsKey);
    if (raw != null) {
      try {
        map = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    map[songId] = text;
    await _prefs.setString(lyricsTextsKey, jsonEncode(map));
  }

  static const lyricsTextsKey = 'lyrics_texts';
}
