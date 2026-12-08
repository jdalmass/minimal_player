import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../media_store.dart';

String formatDuration(Duration value) {
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  final hours = value.inHours;
  if (hours > 0) {
    return '$hours:$minutes:$seconds';
  }
  return '$minutes:$seconds';
}

/// Carátula del álbum cuando MediaStore la tiene; si no, genera una abstracta
/// determinista a partir del título (misma canción, mismo color).
class SongArtwork extends StatefulWidget {
  const SongArtwork({
    super.key,
    required this.title,
    required this.size,
    this.artUri,
  });

  final String title;
  final double size;
  final String? artUri;

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  final _media = MediaStoreService();
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SongArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artUri != widget.artUri) _load();
  }

  void _load() {
    final uri = widget.artUri;
    if (uri == null || uri.isEmpty) {
      _bytes = null;
      return;
    }
    _media.readUri(uri).then((bytes) {
      // Ignora la respuesta si mientras tanto cambió la canción.
      if (!mounted || widget.artUri != uri) return;
      setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.size * 0.1),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: _bytes != null
            ? Image.memory(
                _bytes!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _generated(),
              )
            : _generated(),
      ),
    );
  }

  Widget _generated() {
    final seed = widget.title.codeUnits.fold<int>(0, (sum, char) => sum + char);
    final hue = (seed % 360).toDouble();
    final base = HSLColor.fromAHSL(1, hue, 0.45, 0.42).toColor();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            base,
            HSLColor.fromAHSL(1, (hue + 40) % 360, 0.5, 0.3).toColor(),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: widget.size * 0.34,
        color: Colors.white.withValues(alpha: 0.85),
      ),
    );
  }
}

/// Icono de "sonando ahora": barras que se mueven mientras reproduce.
class SoundWave extends StatefulWidget {
  const SoundWave({
    super.key,
    required this.playing,
    required this.color,
  });

  final bool playing;
  final Color color;

  @override
  State<SoundWave> createState() => _SoundWaveState();
}

class _SoundWaveState extends State<SoundWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant SoundWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.playing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final phase = widget.playing ? _controller.value * 2 * pi : 0.4;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                width: 3,
                height: 6 + 15 * (0.5 + 0.5 * sin(phase + i * 0.85)),
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        );
      },
    );
  }
}
