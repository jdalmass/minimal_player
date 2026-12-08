import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../audio_handler.dart';
import '../constants.dart';
import '../library_store.dart';
import '../media_store.dart';
import '../song.dart';

/// Muestra las carpetas con música detectadas y permite elegir cualquiera.
class FoldersScreen extends StatefulWidget {
  const FoldersScreen({
    super.key,
    required this.handler,
    required this.store,
  });

  final AppAudioHandler handler;
  final LibraryStore store;

  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
  final _media = MediaStoreService();
  List<MediaSong> _songs = <MediaSong>[];
  bool _loading = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final granted = await _media.ensurePermission();
    var songs = (granted ? await _media.queryAudio() : null) ?? <MediaSong>[];

    if (songs.isEmpty && !Platform.isAndroid) {
      songs = _scanDesktopFolders();
    }

    if (!mounted) return;
    setState(() {
      _songs = songs;
      _loading = false;
      _message = !granted
          ? 'Concede permiso de audio para detectar tus carpetas.'
          : songs.isEmpty
              ? 'No se detectó música. Pulsa “Elegir carpeta”.'
              : null;
    });
  }

  /// En escritorio no hay MediaStore: se escanean Music y Descargas.
  List<MediaSong> _scanDesktopFolders() {
    final home = Platform.environment['HOME'];
    if (home == null) return <MediaSong>[];
    final found = <MediaSong>[];
    for (final name in ['Music', 'Descargas', 'Downloads']) {
      final dir = Directory('$home/$name');
      if (!dir.existsSync()) continue;
      try {
        for (final file in dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => isAudioFile(file.path))) {
          final song = Song.fromPath(file.path);
          found.add(
            MediaSong(
              uri: file.path,
              path: file.path,
              title: song.title,
              artist: song.artist,
              album: song.album,
              duration: Duration.zero,
              relativePath: name,
            ),
          );
        }
      } catch (_) {
        // Carpeta no legible.
      }
    }
    return found;
  }

  Map<String, List<MediaSong>> get _groups {
    final groups = <String, List<MediaSong>>{};
    for (final song in _songs) {
      groups.putIfAbsent(song.folderPath, () => <MediaSong>[]).add(song);
    }
    final sorted = groups.entries.toList()
      ..sort(
        (a, b) => a.key.split('/').last.toLowerCase().compareTo(
              b.key.split('/').last.toLowerCase(),
            ),
      );
    return Map.fromEntries(sorted);
  }

  Future<void> _useFolder(String folder) async {
    final normalized = folder.replaceAll('\\', '/');
    final songs = _songs
        .where(
          (song) =>
              song.folderPath == normalized ||
              song.folderPath.startsWith('$normalized/'),
        )
        .map((song) => song.toSong())
        .toList();

    if (songs.isEmpty) {
      try {
        songs.addAll(
          Directory(normalized)
              .listSync(recursive: true)
              .whereType<File>()
              .map((file) => file.path)
              .where(isAudioFile)
              .map(Song.fromPath),
        );
      } catch (_) {
        // Sin acceso directo: MediaStore ya fue consultado arriba.
      }
    }

    if (songs.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se encontraron canciones ahí')),
        );
      }
      return;
    }

    final all = await widget.store.addSongs(songs);
    await widget.handler.replaceQueue(all);
    await widget.store.saveFolder(normalized);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickFolder() async {
    final directory = await FilePicker.getDirectoryPath();
    if (directory == null || directory.isEmpty) return;
    await _useFolder(directory);
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    final selected = widget.store.loadFolder();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carpetas de música'),
        actions: [
          IconButton(
            tooltip: 'Volver a detectar',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      _message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: groups.isEmpty
                      ? const SizedBox.shrink()
                      : ListView.separated(
                          itemCount: groups.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, indent: 72),
                          itemBuilder: (context, index) {
                            final entry = groups.entries.elementAt(index);
                            final isSelected = selected == entry.key;
                            return ListTile(
                              leading: Icon(
                                isSelected
                                    ? Icons.library_music_rounded
                                    : Icons.folder_rounded,
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              title: Text(
                                entry.key.split('/').last,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${entry.value.length} canción(es)  ·  ${entry.key}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: isSelected
                                  ? const Icon(Icons.check_circle_rounded)
                                  : const Icon(Icons.add_rounded),
                              selected: isSelected,
                              onTap: () => _useFolder(entry.key),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _pickFolder,
        icon: const Icon(Icons.folder_open_rounded),
        label: const Text('Elegir carpeta'),
      ),
    );
  }
}
