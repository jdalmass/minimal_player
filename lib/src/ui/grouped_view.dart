import 'package:flutter/material.dart';

import '../audio_handler.dart';
import '../song.dart';
import 'widgets.dart';

/// Forma de agrupar la biblioteca en las vistas secundarias.
enum LibraryGroup { folder, artist, album }

/// Lista agrupada de canciones: carpetas, artistas o álbumes.
class GroupedLibraryView extends StatelessWidget {
  const GroupedLibraryView({
    super.key,
    required this.songs,
    required this.group,
    required this.handler,
  });

  final List<Song> songs;
  final LibraryGroup group;
  final AppAudioHandler handler;

  String _keyOf(Song song) => switch (group) {
        LibraryGroup.folder => song.displayFolder,
        LibraryGroup.artist => song.artist,
        LibraryGroup.album => song.displayAlbum,
      };

  IconData get _icon => switch (group) {
        LibraryGroup.folder => Icons.folder_rounded,
        LibraryGroup.artist => Icons.person_outline_rounded,
        LibraryGroup.album => Icons.album_rounded,
      };

  Future<void> _play(Song song) async {
    final index = handler.queue.value.indexWhere((item) => item.id == song.id);
    if (index < 0) return;
    await handler.skipToQueueItem(index);
    await handler.play();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Song>>{};
    for (final song in songs) {
      groups.putIfAbsent(_keyOf(song), () => <Song>[]).add(song);
    }
    final entries = groups.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));

    return ListView.separated(
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final count = entry.value.length;
        return ExpansionTile(
          leading: Icon(
            _icon,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            entry.key,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text('$count canción${count == 1 ? '' : 'es'}'),
          children: [
            for (final song in entry.value)
              ListTile(
                leading: SongArtwork(
                  title: song.title,
                  size: 40,
                  artUri: song.artUri.isEmpty ? null : song.artUri,
                ),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  group == LibraryGroup.artist ? song.displayAlbum : song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _play(song),
              ),
          ],
        );
      },
    );
  }
}
