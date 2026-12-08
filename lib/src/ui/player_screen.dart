import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../audio_handler.dart';
import '../library_store.dart';
import '../song.dart';
import 'lyrics_screen.dart';
import 'tag_editor_screen.dart';
import 'widgets.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({
    super.key,
    required this.handler,
    required this.store,
    required this.onSongUpdated,
  });

  final AppAudioHandler handler;
  final LibraryStore store;
  final ValueChanged<Song> onSongUpdated;

  @override
  Widget build(BuildContext context) {
    // Se redibuja al cambiar de canción o al editar sus etiquetas.
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: handler.mediaItem.value,
      builder: (context, snapshot) => _buildPlayer(context, snapshot.data),
    );
  }

  Widget _buildPlayer(BuildContext context, MediaItem? item) {
    final title = item?.title ?? 'Sin título';
    final artist = item?.artist ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reproduciendo'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Editar etiquetas',
            icon: const Icon(Icons.edit_note_rounded),
            onPressed: () => _openTags(context, item),
          ),
          IconButton(
            tooltip: 'Cola de reproducción',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => _showQueue(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Hero(
                        tag: 'song-artwork',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openLyrics(context, item),
                            borderRadius: BorderRadius.circular(24),
                            child: SongArtwork(
                              title: title,
                              size: MediaQuery.sizeOf(context)
                                  .width
                                  .clamp(220.0, 340.0),
                              artUri: item?.artUri?.toString(),
                            ),
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lyrics_rounded,
                                size: 15, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'Toca para ver letras',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                shadows: [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                artist,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 28),
              ValueListenableBuilder<Duration>(
                valueListenable: handler.position,
                builder: (context, position, _) {
                  return ValueListenableBuilder<Duration?>(
                    valueListenable: handler.duration,
                    builder: (context, duration, _) {
                      final totalMs = duration == null || duration.inMilliseconds < 1
                          ? 1
                          : duration.inMilliseconds;
                      final currentMs =
                          position.inMilliseconds.clamp(0, totalMs).toDouble();
                      return Column(
                        children: [
                          Slider(
                            value: currentMs,
                            max: totalMs.toDouble(),
                            onChanged: (value) =>
                                handler.seek(Duration(milliseconds: value.toInt())),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              textDirection: TextDirection.ltr,
                              children: [
                                Text(formatDuration(position)),
                                Text(formatDuration(duration ?? Duration.zero)),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 28),
              _Controls(handler: handler),
              const SizedBox(height: 34),
            ],
          ),
        ),
      ),
    );
  }

  Song _currentSong(MediaItem? item) => store.loadSongs().firstWhere(
        (song) => song.id == item?.id,
        orElse: () => Song(
          path: item?.id ?? '',
          title: item?.title ?? 'Sin título',
          artist: item?.artist ?? '',
          album: item?.album ?? '',
          artUri: item?.artUri?.toString() ?? '',
        ),
      );

  void _openLyrics(BuildContext context, MediaItem? item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LyricsScreen(
          handler: handler,
          store: store,
          song: _currentSong(item),
        ),
      ),
    );
  }

  void _openTags(BuildContext context, MediaItem? item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TagEditorScreen(
          song: _currentSong(item),
          store: store,
          onSaved: onSongUpdated,
        ),
      ),
    );
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StreamBuilder<List<MediaItem>>(
        stream: handler.queue,
        builder: (context, snapshot) {
          final items = snapshot.data ?? <MediaItem>[];
          final currentId = handler.mediaItem.value?.id;
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final song = items[index];
              return ListTile(
                leading: SongArtwork(
                  title: song.title,
                  size: 42,
                  artUri: song.artUri?.toString(),
                ),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  song.artist ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                selected: song.id == currentId,
                selectedTileColor: Theme.of(sheetContext)
                    .colorScheme
                    .primaryContainer
                    .withValues(alpha: 0.35),
                onTap: () {
                  handler.skipToQueueItem(index);
                  handler.play();
                  Navigator.pop(sheetContext);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.handler});

  final AppAudioHandler handler;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snapshot) {
        final playing = snapshot.data?.playing ?? false;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ValueListenableBuilder<AudioServiceShuffleMode>(
              valueListenable: handler.shuffleMode,
              builder: (context, mode, _) {
                final active = mode == AudioServiceShuffleMode.all;
                return IconButton(
                  tooltip: active ? 'Desactivar aleatorio' : 'Aleatorio',
                  icon: const Icon(Icons.shuffle_rounded),
                  color: active ? Theme.of(context).colorScheme.primary : null,
                  onPressed: () => handler.setShuffleMode(
                    active
                        ? AudioServiceShuffleMode.none
                        : AudioServiceShuffleMode.all,
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Anterior',
              icon: const Icon(Icons.skip_previous_rounded, size: 34),
              onPressed: handler.skipToPrevious,
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                minimumSize: const Size(72, 72),
              ),
              onPressed: () => playing ? handler.pause() : handler.play(),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 36,
              ),
            ),
            IconButton(
              tooltip: 'Siguiente',
              icon: const Icon(Icons.skip_next_rounded, size: 34),
              onPressed: handler.skipToNext,
            ),
            ValueListenableBuilder<AudioServiceRepeatMode>(
              valueListenable: handler.repeatMode,
              builder: (context, mode, _) {
                final active = mode != AudioServiceRepeatMode.none;
                return IconButton(
                  tooltip: switch (mode) {
                    AudioServiceRepeatMode.one => 'Repetir canción',
                    AudioServiceRepeatMode.all => 'Repetir lista',
                    _ => 'Repetir',
                  },
                  icon: Icon(
                    mode == AudioServiceRepeatMode.one
                        ? Icons.repeat_one_rounded
                        : Icons.repeat_rounded,
                  ),
                  color: active ? Theme.of(context).colorScheme.primary : null,
                  onPressed: () => handler.setRepeatMode(switch (mode) {
                    AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                    AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
                    AudioServiceRepeatMode.one => AudioServiceRepeatMode.none,
                    _ => AudioServiceRepeatMode.none,
                  }),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
