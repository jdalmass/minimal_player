import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../audio_handler.dart';
import '../constants.dart';
import '../library_store.dart';
import '../media_store.dart';
import '../song.dart';
import 'equalizer_screen.dart';
import 'folders_screen.dart';
import 'grouped_view.dart';
import 'player_screen.dart';
import 'tag_editor_screen.dart';
import 'updates_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.handler,
    required this.store,
  });

  final AppAudioHandler handler;
  final LibraryStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _media = MediaStoreService();
  int _section = 0;
  List<Song> _songs = <Song>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _songs = widget.store.loadSongs();
    _syncFolder();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncFolder();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _songs = widget.store.loadSongs());
  }

  /// Sincroniza la carpeta elegida: nuevas canciones, bajas y etiquetas.
  Future<void> _syncFolder({bool notify = false, bool scan = false}) async {
    if (!Platform.isAndroid) return;
    final folder = widget.store.loadFolder();
    if (folder == null || folder.isEmpty) return;
    if (scan) await _media.scanFolder(folder);

    final songs = await _media.queryAudio();
    // Consulta fallida: sincronizar ahora borraría la carpeta de la biblioteca.
    if (songs == null) return;
    final inFolder = songs
        .where(
          (song) =>
              song.folderPath == folder ||
              song.folderPath.startsWith('$folder/'),
        )
        .map((song) => song.toSong())
        .toList();
    final all = await widget.store.syncFolder(folder, inFolder);
    await widget.handler.replaceQueue(all);
    _refresh();
    if (notify && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Carpeta sincronizada: ${inFolder.length} canción(es)'),
        ),
      );
    }
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.audio,
      allowMultiple: true,
      withData: false,
    );
    if (result == null) return;
    await _addSongs(
      result.files.map((file) => file.path).whereType<String>().map(Song.fromPath),
    );
  }

  Future<void> _pickFolder() async {
    final directory = await FilePicker.getDirectoryPath();
    if (directory == null || directory.isEmpty) return;
    await _addDirectory(directory);
  }

  /// Carga una carpeta: usa MediaStore en Android y escanea el disco en escritorio.
  Future<void> _addDirectory(String directory) async {
    final normalized = directory.replaceAll('\\', '/');
    final songs = <Song>[];

    if (Platform.isAndroid) {
      final found = await _media.queryAudio() ?? <MediaSong>[];
      songs.addAll(
        found
            .where(
              (song) =>
                  song.folderPath == normalized ||
                  song.folderPath.startsWith('$normalized/'),
            )
            .map((song) => song.toSong()),
      );
    }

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
        // En Android 11+ puede no haber acceso directo; MediaStore ya cubrió.
      }
    }

    await widget.store.saveFolder(normalized);
    await _addSongs(songs, message: 'Carpeta: ${normalized.split('/').last}');
  }

  Future<void> _addSongs(
    Iterable<Song> incoming, {
    bool notify = true,
    String? message,
  }) async {
    final songs = incoming.toList();
    if (songs.isEmpty) {
      if (notify && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se encontraron canciones ahí')),
        );
      }
      return;
    }
    final all = await widget.store.addSongs(songs);
    await widget.handler.replaceQueue(all);
    _refresh();
    if (notify && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? '${songs.length} canción(es) añadida(s)')),
      );
    }
  }

  void _openTagsFor(MediaItem item) {
    final song = _songs.firstWhere(
      (song) => song.id == item.id,
      orElse: () => Song(
        path: item.id,
        title: item.title,
        artist: item.artist ?? '',
        album: item.album ?? '',
        artUri: item.artUri?.toString() ?? '',
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TagEditorScreen(
          song: song,
          store: widget.store,
          onSaved: (updated) {
            widget.handler.updateSong(updated);
            _refresh();
          },
        ),
      ),
    );
  }

  Future<void> _remove(String id) async {
    await widget.store.remove(id);
    await widget.handler.replaceQueue(widget.store.loadSongs());
    _refresh();
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Vaciar biblioteca?'),
        content: const Text(
          'Se quitarán las canciones de la lista. Los archivos no se borrarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.store.clear();
    await widget.handler.replaceQueue(<Song>[]);
    _refresh();
  }

  void _openPlayer() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          handler: widget.handler,
          store: widget.store,
          onSongUpdated: (song) {
            widget.handler.updateSong(song);
            _refresh();
          },
        ),
      ),
    );
  }

  Future<void> _openFolders() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoldersScreen(
          handler: widget.handler,
          store: widget.store,
        ),
      ),
    );
    _refresh();
  }

  void _openUpdates() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UpdatesScreen(store: widget.store),
      ),
    );
  }

  void _openEqualizer() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EqualizerScreen(
          handler: widget.handler,
          store: widget.store,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Música'),
        actions: [
          IconButton(
            tooltip: 'Sincronizar carpeta',
            icon: const Icon(Icons.sync_rounded),
            onPressed: () => _syncFolder(notify: true, scan: true),
          ),
          IconButton(
            tooltip: 'Añadir canciones',
            icon: const Icon(Icons.add_rounded),
            onPressed: _pickFiles,
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'files':
                  _pickFiles();
                case 'folder':
                  _pickFolder();
                case 'folders':
                  _openFolders();
                case 'updates':
                  _openUpdates();
                case 'equalizer':
                  _openEqualizer();
                case 'clear':
                  _clear();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'files', child: Text('Añadir canciones')),
              PopupMenuItem(value: 'folder', child: Text('Elegir carpeta')),
              PopupMenuItem(
                value: 'folders',
                child: Text('Carpetas detectadas'),
              ),
              PopupMenuItem(
                value: 'updates',
                child: Text('Actualizaciones'),
              ),
              PopupMenuItem(
                value: 'equalizer',
                child: Text('Ecualizador'),
              ),
              PopupMenuItem(value: 'clear', child: Text('Vaciar biblioteca')),
            ],
          ),
        ],
      ),
      body: _section == 0
          ? StreamBuilder<List<MediaItem>>(
              stream: widget.handler.queue,
              builder: (context, snapshot) {
                final items = snapshot.data ?? <MediaItem>[];
                if (items.isEmpty) {
                  return _EmptyState(onAdd: _pickFiles, onScan: _openFolders);
                }
                return StreamBuilder<MediaItem?>(
                  stream: widget.handler.mediaItem,
                  builder: (context, currentSnapshot) {
                    final currentId = currentSnapshot.data?.id;
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 72),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isCurrent = item.id == currentId;
                        return ListTile(
                          leading: SizedBox(
                            width: 40,
                            child: isCurrent
                                ? StreamBuilder<PlaybackState>(
                                    stream: widget.handler.playbackState,
                                    builder: (context, playingSnapshot) {
                                      return SoundWave(
                                        playing:
                                            playingSnapshot.data?.playing ?? false,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      );
                                    },
                                  )
                                : Center(
                                    child: Text(
                                      '${index + 1}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isCurrent
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            item.artist ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Opciones de la canción',
                            onSelected: (value) {
                              if (value == 'tags') {
                                _openTagsFor(item);
                              } else {
                                _remove(item.id);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'tags',
                                child: Text('Editar etiquetas'),
                              ),
                              PopupMenuItem(
                                value: 'remove',
                                child: Text('Quitar de la lista'),
                              ),
                            ],
                          ),
                          selected: isCurrent,
                          selectedTileColor: Theme.of(context)
                              .colorScheme
                              .primaryContainer
                              .withValues(alpha: 0.35),
                          onTap: () async {
                            await widget.handler.skipToQueueItem(index);
                            await widget.handler.play();
                          },
                        );
                      },
                    );
                  },
                );
              },
            )
          : _songs.isEmpty
              ? _EmptyState(onAdd: _pickFiles, onScan: _openFolders)
              : GroupedLibraryView(
                  songs: _songs,
                  group: switch (_section) {
                    1 => LibraryGroup.artist,
                    2 => LibraryGroup.album,
                    _ => LibraryGroup.folder,
                  },
                  handler: widget.handler,
                ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StreamBuilder<MediaItem?>(
            stream: widget.handler.mediaItem,
            builder: (context, snapshot) {
              final item = snapshot.data;
              if (item == null) return const SizedBox.shrink();
              return _MiniPlayer(
                handler: widget.handler,
                item: item,
                onTap: _openPlayer,
              );
            },
          ),
          NavigationBar(
            selectedIndex: _section,
            onDestinationSelected: (index) =>
                setState(() => _section = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.music_note_outlined),
                selectedIcon: Icon(Icons.music_note_rounded),
                label: 'Canciones',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Artistas',
              ),
              NavigationDestination(
                icon: Icon(Icons.album_outlined),
                selectedIcon: Icon(Icons.album_rounded),
                label: 'Álbumes',
              ),
              NavigationDestination(
                icon: Icon(Icons.folder_outlined),
                selectedIcon: Icon(Icons.folder_rounded),
                label: 'Carpetas',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd, required this.onScan});

  final VoidCallback onAdd;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note_rounded,
              size: 72,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 20),
            Text(
              'Tu biblioteca está vacía',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Detecta tus carpetas de música o añade canciones.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onScan,
              icon: const Icon(Icons.folder_rounded),
              label: const Text('Detectar carpetas'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Añadir archivos'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({
    required this.handler,
    required this.item,
    required this.onTap,
  });

  final AppAudioHandler handler;
  final MediaItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: StreamBuilder<PlaybackState>(
        stream: handler.playbackState,
        builder: (context, snapshot) {
          final playing = snapshot.data?.playing ?? false;
          return Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: ListTile(
              leading: SongArtwork(
                title: item.title,
                size: 48,
                artUri: item.artUri?.toString(),
              ),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                item.artist ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: playing ? 'Pausar' : 'Reproducir',
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                    onPressed: () => playing ? handler.pause() : handler.play(),
                  ),
                  IconButton(
                    tooltip: 'Siguiente',
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: handler.skipToNext,
                  ),
                ],
              ),
              onTap: onTap,
            ),
          );
        },
      ),
    );
  }
}
