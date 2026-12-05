import 'package:flutter/material.dart';

import '../library_store.dart';
import '../lyrics_service.dart';
import '../song.dart';

/// Editor de etiquetas (título, artista y álbum) de la canción actual.
class TagEditorScreen extends StatefulWidget {
  const TagEditorScreen({
    super.key,
    required this.song,
    required this.store,
    required this.onSaved,
  });

  final Song song;
  final LibraryStore store;
  final ValueChanged<Song> onSaved;

  @override
  State<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends State<TagEditorScreen> {
  final _service = LyricsService();
  late final TextEditingController _title;
  late final TextEditingController _artist;
  late final TextEditingController _album;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.song.title);
    _artist = TextEditingController(text: widget.song.artist);
    _album = TextEditingController(text: widget.song.album);
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final updated = widget.song.copyWith(
      title: _title.text.trim().isEmpty ? widget.song.title : _title.text.trim(),
      artist: _artist.text.trim(),
      album: _album.text.trim(),
    );
    final written = await _service.writeTags(
      widget.song,
      title: updated.title,
      artist: updated.artist,
      album: updated.album,
    );
    await widget.store.updateSong(updated);
    widget.onSaved(updated);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          written
              ? 'Etiquetas guardadas en el archivo.'
              : 'Etiquetas guardadas en la app (Android no permitió '
                  'modificar el archivo).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Editar etiquetas')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Título'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _artist,
            decoration: const InputDecoration(labelText: 'Artista'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _album,
            decoration: const InputDecoration(labelText: 'Álbum'),
          ),
          const SizedBox(height: 8),
          Text(
            'Los cambios se guardan en la app y, si Android lo permite, '
            'también dentro del archivo de música.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _save,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.save_rounded),
        label: const Text('Guardar'),
      ),
    );
  }
}
