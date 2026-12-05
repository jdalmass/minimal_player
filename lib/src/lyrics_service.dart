import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:http/http.dart' as http;

import 'media_store.dart';
import 'song.dart';

/// Letra encontrada en la web (LRCLIB, base de datos libre de letras LRC).
class LyricResult {
  const LyricResult({
    required this.track,
    required this.artist,
    required this.album,
    required this.text,
    required this.synced,
  });

  final String track;
  final String artist;
  final String album;
  final String text;
  final bool synced;
}

/// Busca letras dentro del archivo y en una base de datos online.
class LyricsService {
  static const _searchUrl = 'https://lrclib.net/api/search';
  final _media = MediaStoreService();

  File? _writableFile(Song song) {
    final source = song.filePath.isNotEmpty ? song.filePath : song.path;
    if (source.isEmpty || source.startsWith('content://')) return null;
    final file = File(source);
    return file.existsSync() ? file : null;
  }

  /// Guarda la letra dentro del archivo de música (etiqueta ID3 USLT, etc.).
  /// Devuelve false si Android no permite escribir ese archivo.
  Future<bool> attachLyrics(Song song, String text) async {
    final file = _writableFile(song);
    if (file == null) return false;
    try {
      updateMetadata(file, (tag) => tag.setLyrics(text));
      await _media.scanFile(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Modifica título, artista y álbum dentro del archivo de música.
  /// Devuelve false si el sistema no permite escribirlo.
  Future<bool> writeTags(
    Song song, {
    required String title,
    required String artist,
    required String album,
  }) async {
    final file = _writableFile(song);
    if (file == null) return false;
    try {
      updateMetadata(file, (tag) {
        tag.setTitle(title.trim());
        tag.setArtist(artist.trim());
        tag.setAlbum(album.trim());
      });
      await _media.scanFile(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lee la letra incrustada en el archivo (ID3 USLT, Vorbis, MP4...).
  Future<String?> readEmbedded(Song song) async {
    final file = _writableFile(song);
    if (file == null) return null;
    try {
      final metadata = readMetadata(file, getImage: false);
      final lyrics = metadata.lyrics?.trim();
      return (lyrics == null || lyrics.isEmpty) ? null : lyrics;
    } catch (_) {
      return null;
    }
  }

  /// Busca letras por título/artista/álbum. Devuelve coincidencias con texto.
  Future<List<LyricResult>> searchWeb({
    required String title,
    String artist = '',
    String album = '',
  }) async {
    if (title.trim().isEmpty) return <LyricResult>[];
    final query = <String, String>{'track_name': title.trim()};
    if (artist.trim().isNotEmpty) query['artist_name'] = artist.trim();
    if (album.trim().isNotEmpty) query['album_name'] = album.trim();

    final uri = Uri.parse(_searchUrl).replace(queryParameters: query);
    final response = await http
        .get(
          uri,
          headers: const <String, String>{
            'User-Agent': 'MinimalPlayer/1.3 (Android music player)',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return <LyricResult>[];

    final decoded = jsonDecode(response.body);
    if (decoded is! List) return <LyricResult>[];

    final results = <LyricResult>[];
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      final synced = (item['syncedLyrics'] as String?)?.trim() ?? '';
      final plain = (item['plainLyrics'] as String?)?.trim() ?? '';
      final text = synced.isNotEmpty ? synced : plain;
      if (text.isEmpty) continue;
      results.add(
        LyricResult(
          track: (item['trackName'] as String?)?.trim().isNotEmpty == true
              ? item['trackName'] as String
              : title.trim(),
          artist: (item['artistName'] as String?) ?? '',
          album: (item['albumName'] as String?) ?? '',
          text: text,
          synced: synced.isNotEmpty,
        ),
      );
    }
    return results;
  }
}
