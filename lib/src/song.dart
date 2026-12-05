/// Una canción de la biblioteca local.
///
/// El `path` se usa como identificador estable: es lo que se guarda en
/// SharedPreferences y lo que recibe `just_audio` para reproducir el archivo.
class Song {
  const Song({
    required this.path,
    required this.title,
    required this.artist,
    this.album = '',
    this.folder = '',
    this.artUri = '',
    this.lyricsPath = '',
    this.filePath = '',
  });

  final String path;
  final String title;
  final String artist;
  final String album;
  final String folder;
  final String artUri;
  final String lyricsPath;
  final String filePath;

  String get id => path;

  Song copyWith({
    String? path,
    String? title,
    String? artist,
    String? album,
    String? folder,
    String? artUri,
    String? lyricsPath,
    String? filePath,
  }) =>
      Song(
        path: path ?? this.path,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        folder: folder ?? this.folder,
        artUri: artUri ?? this.artUri,
        lyricsPath: lyricsPath ?? this.lyricsPath,
        filePath: filePath ?? this.filePath,
      );

  String get displayAlbum => album.isEmpty ? 'Álbum desconocido' : album;

  String get displayFolder {
    if (folder.isNotEmpty) return folder;
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    if (slash <= 0) return 'Música';
    final name = normalized.substring(0, slash).split('/').last;
    return name.isEmpty ? 'Música' : name;
  }

  factory Song.fromPath(
    String path, {
    String? album,
    String? folder,
    String? artUri,
    String? lyricsPath,
    String? filePath,
  }) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final base = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final parts = base.split(' - ');

    String title = base.trim().isEmpty ? name : base.trim();
    String artist = 'Artista desconocido';
    if (parts.length > 1) {
      final candidate = parts.first.trim();
      final rest = parts.sublist(1).join(' - ').trim();
      if (candidate.isNotEmpty && rest.isNotEmpty) {
        artist = candidate;
        title = rest;
      }
    }

    return Song(
      path: path,
      title: title,
      artist: artist,
      album: album ?? '',
      folder: folder ?? '',
      artUri: artUri ?? '',
      lyricsPath: lyricsPath ?? '',
      filePath: filePath ?? '',
    );
  }

  @override
  bool operator ==(Object other) => other is Song && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
