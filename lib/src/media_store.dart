import 'package:flutter/services.dart';

import 'song.dart';

/// Entrada devuelta por MediaStore en Android.
class MediaSong {
  const MediaSong({
    required this.uri,
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    this.albumId = 0,
    required this.duration,
    required this.relativePath,
  });

  final String uri;
  final String path;
  final String title;
  final String artist;
  final String album;
  final int albumId;
  final Duration duration;
  final String relativePath;

  String get artUri => albumId > 0
      ? 'content://media/external/audio/albumart/$albumId'
      : '';

  Song toSong() => Song(
        path: uri,
        title: title.isEmpty ? Uri.parse(uri).pathSegments.last : title,
        artist: artist.isEmpty ? 'Artista desconocido' : artist,
        album: album,
        folder: folderPath,
        artUri: artUri,
        filePath: path,
      );

  factory MediaSong.fromMap(Map<dynamic, dynamic> map) => MediaSong(
        uri: map['uri'] as String? ?? '',
        path: map['path'] as String? ?? '',
        title: map['title'] as String? ?? '',
        artist: map['artist'] as String? ?? '',
        album: map['album'] as String? ?? '',
        albumId: (map['albumId'] as num?)?.toInt() ?? 0,
        duration: Duration(milliseconds: (map['duration'] as num?)?.toInt() ?? 0),
        relativePath: map['relativePath'] as String? ?? '',
      );

  /// Ruta real de la carpeta contenedora, a partir del archivo.
  String get folderPath {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    return slash <= 0 ? normalized : normalized.substring(0, slash);
  }

  /// Nombre de la carpeta contenedora.
  String get folder {
    final name = folderPath.split('/').last;
    return name.isEmpty ? 'Música' : name;
  }
}

/// Puente con el código nativo para MediaStore, carátulas y APKs.
class MediaStoreService {
  static const _channel = MethodChannel('minimal_player/media');

  Future<bool> ensurePermission() async {
    try {
      return await _channel.invokeMethod<bool>('ensurePermission') ?? false;
    } on MissingPluginException {
      return true; // Escritorio: no hay permisos de almacenamiento.
    } catch (_) {
      return false;
    }
  }

  /// Devuelve `null` si la consulta falla (por ejemplo, sin permiso), para no
  /// confundirlo con "no hay canciones".
  Future<List<MediaSong>?> queryAudio() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('queryAudio') ?? [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(MediaSong.fromMap)
          .where((song) => song.uri.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return <MediaSong>[];
    } catch (_) {
      return null;
    }
  }

  /// Lee una URI `content://` (por ejemplo, la carátula del álbum).
  Future<Uint8List?> readUri(String uri) async {
    try {
      return await _channel.invokeMethod<Uint8List>(
        'readUri',
        <String, dynamic>{'uri': uri},
      );
    } catch (_) {
      return null;
    }
  }

  /// Lee un archivo de texto (ruta directa o `content://`).
  Future<String?> readText(String path) async {
    try {
      return await _channel.invokeMethod<String>(
        'readText',
        <String, dynamic>{'path': path},
      );
    } catch (_) {
      return null;
    }
  }

  /// Indexa en MediaStore las canciones nuevas de una carpeta.
  Future<int> scanFolder(String path) async {
    try {
      return await _channel.invokeMethod<int>(
        'scanFolder',
        <String, dynamic>{'path': path},
      ) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Avisa a Android de que un archivo de audio cambió (etiquetas/letras).
  Future<void> scanFile(String path) async {
    try {
      await _channel.invokeMethod<bool>(
        'scanFile',
        <String, dynamic>{'path': path},
      );
    } catch (_) {}
  }

  Future<void> installApk(String path) async {
    await _channel.invokeMethod<void>('installApk', <String, dynamic>{'path': path});
  }
}
