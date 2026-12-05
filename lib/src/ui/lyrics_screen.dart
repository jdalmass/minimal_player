import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../audio_handler.dart';
import '../library_store.dart';
import '../lyrics_service.dart';
import '../media_store.dart';
import '../song.dart';

class LyricLine {
  const LyricLine(this.time, this.text);

  final Duration? time;
  final String text;
}

/// Letras: archivo junto a la canción, etiqueta incrustada o descarga web.
class LyricsScreen extends StatefulWidget {
  const LyricsScreen({
    super.key,
    required this.handler,
    required this.store,
    required this.song,
  });

  final AppAudioHandler handler;
  final LibraryStore store;
  final Song song;

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  final _media = MediaStoreService();
  final _service = LyricsService();
  String? _text;
  List<LyricLine> _lines = <LyricLine>[];
  bool _loading = true;
  bool _searching = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    String? found = widget.store.loadLyricsText(widget.song.id);

    if (found == null || found.trim().isEmpty) {
      final custom = widget.store.loadLyricsPath(widget.song.id);
      final candidates = <String>[
        if (custom != null && custom.isNotEmpty) custom,
        ..._sidecarCandidates(),
      ];
      for (final path in candidates) {
        final text = await _media.readText(path);
        if (text != null && text.trim().isNotEmpty) {
          found = text;
          break;
        }
      }
    }

    if (found == null || found.trim().isEmpty) {
      found = await _service.readEmbedded(widget.song);
    }

    if (!mounted) return;
    if (found != null && found.trim().isNotEmpty) {
      setState(() {
        _text = found;
        _lines = _parse(found!);
        _loading = false;
        _searching = false;
        _status = null;
      });
      return;
    }

    setState(() {
      _text = null;
      _lines = <LyricLine>[];
      _loading = false;
    });
    await _autoSearch();
  }

  List<String> _sidecarCandidates() {
    final source = widget.song.filePath.isNotEmpty
        ? widget.song.filePath
        : widget.song.path;
    if (source.isEmpty) return <String>[];
    final dot = source.lastIndexOf('.');
    final base = dot > 0 ? source.substring(0, dot) : source;
    return [
      '$base.lrc',
      '$base.LRC',
      '$base.txt',
      '$base.TXT',
    ];
  }

  /// Descarga automáticamente la primera coincidencia y la guarda en la canción.
  Future<void> _autoSearch() async {
    if (!mounted) return;
    setState(() {
      _searching = true;
      _status = null;
    });
    try {
      final results = await _service.searchWeb(
        title: widget.song.title,
        artist: widget.song.artist == 'Artista desconocido'
            ? ''
            : widget.song.artist,
        album: widget.song.album,
      );
      if (!mounted) return;
      if (results.isEmpty) {
        setState(() {
          _searching = false;
          _status = 'No encontré letras automáticamente. Puedes buscarlas '
              'manualmente o elegir un archivo.';
        });
        return;
      }
      await _applyResult(results.first);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _status = 'No pude conectar con la base de letras. Revisa tu conexión.';
      });
    }
  }

  Future<void> _applyResult(LyricResult result) async {
    await widget.store.saveLyricsText(widget.song.id, result.text);
    final written = await _service.attachLyrics(widget.song, result.text);
    if (!mounted) return;
    setState(() {
      _text = result.text;
      _lines = _parse(result.text);
      _searching = false;
      _status = written
          ? 'Letras descargadas y guardadas en la canción.'
          : 'Letras descargadas y guardadas en la app (Android no permitió '
              'modificar el archivo).';
    });
  }

  List<LyricLine> _parse(String text) {
    final result = <LyricLine>[];
    final timestamps = RegExp(r'^\[(\d{1,3}):(\d{2}(?:[.:]\d+)?)\]');
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      var rest = raw.trim();
      Duration? time;
      while (true) {
        final match = timestamps.firstMatch(rest);
        if (match == null) break;
        final minutes = int.tryParse(match.group(1)!) ?? 0;
        final seconds =
            double.tryParse(match.group(2)!.replaceAll(':', '.')) ?? 0;
        time ??= Duration(
          milliseconds: ((minutes * 60 + seconds) * 1000).round(),
        );
        rest = rest.substring(match.end).trim();
      }
      if (rest.isEmpty) continue;
      // Ignora cabeceras LRC tipo [ar:Artista].
      if (time == null && rest.startsWith('[') && rest.contains(':')) continue;
      result.add(LyricLine(time, rest));
    }
    result.sort(
      (a, b) => (a.time ?? Duration.zero).compareTo(b.time ?? Duration.zero),
    );
    return result;
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['lrc', 'txt'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    await widget.store.saveLyricsPath(widget.song.id, path);
    await _load();
  }

  Future<void> _showWebSearch() async {
    final result = await showModalBottomSheet<LyricResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => WebLyricSearchSheet(song: widget.song),
    );
    if (result != null) await _applyResult(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Letras'),
        actions: [
          IconButton(
            tooltip: 'Buscar letras en la web',
            icon: const Icon(Icons.search_rounded),
            onPressed: _showWebSearch,
          ),
          IconButton(
            tooltip: 'Elegir archivo de letras',
            icon: const Icon(Icons.folder_open_rounded),
            onPressed: _pickFile,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _searching
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          'Buscando y descargando letras…',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : _text == null
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lyrics_rounded, size: 64),
                            const SizedBox(height: 16),
                            const Text(
                              'No encontré letras para esta canción.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _status ??
                                  'Busca en la web, pon un .lrc/.txt junto a la '
                                  'canción o elige el archivo aquí.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed: _showWebSearch,
                              icon: const Icon(Icons.cloud_download_outlined),
                              label: const Text('Buscar en la web'),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _pickFile,
                              icon: const Icon(Icons.folder_open_rounded),
                              label: const Text('Elegir archivo'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        if (_status != null)
                          Material(
                            color: Theme.of(context).colorScheme.primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _status!,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: _lines.every((line) => line.time == null)
                              ? SingleChildScrollView(
                                  padding: const EdgeInsets.all(20),
                                  child: SelectableText(_text!),
                                )
                              : ValueListenableBuilder<Duration>(
                                  valueListenable: widget.handler.position,
                                  builder: (context, position, _) {
                                    var active = -1;
                                    for (var i = 0; i < _lines.length; i++) {
                                      final time = _lines[i].time;
                                      if (time != null && time <= position) {
                                        active = i;
                                      }
                                    }
                                    return ListView.builder(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 12,
                                      ),
                                      itemCount: _lines.length,
                                      itemBuilder: (context, index) {
                                        final line = _lines[index];
                                        final isActive = index == active;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          child: Text(
                                            line.text,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge
                                                ?.copyWith(
                                                  color: isActive
                                                      ? Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                      : null,
                                                  fontWeight: isActive
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
    );
  }
}

/// Hoja para buscar manualmente y elegir entre varias coincidencias.
class WebLyricSearchSheet extends StatefulWidget {
  const WebLyricSearchSheet({super.key, required this.song});

  final Song song;

  @override
  State<WebLyricSearchSheet> createState() => _WebLyricSearchSheetState();
}

class _WebLyricSearchSheetState extends State<WebLyricSearchSheet> {
  final _service = LyricsService();
  late final TextEditingController _title;
  late final TextEditingController _artist;
  List<LyricResult> _results = <LyricResult>[];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.song.title);
    _artist = TextEditingController(
      text: widget.song.artist == 'Artista desconocido'
          ? ''
          : widget.song.artist,
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
      _results = <LyricResult>[];
    });
    try {
      final results = await _service.searchWeb(
        title: _title.text,
        artist: _artist.text,
        album: widget.song.album,
      );
      if (!mounted) return;
      setState(() {
        _results = results;
        _loading = false;
        if (results.isEmpty) _error = 'Sin resultados. Prueba otro título.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No pude conectar. Revisa tu conexión.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Buscar letras en la web',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Canción',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _artist,
              decoration: const InputDecoration(
                labelText: 'Artista (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _search,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Buscar'),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, textAlign: TextAlign.center),
              )
            else if (_results.isNotEmpty)
              SizedBox(
                height: 320,
                child: ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _results[index];
                    return ListTile(
                      leading: Icon(
                        item.synced
                            ? Icons.subtitles_rounded
                            : Icons.text_snippet_outlined,
                      ),
                      title: Text(
                        item.track,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [item.artist, item.album]
                            .where((value) => value.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).pop(item),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
