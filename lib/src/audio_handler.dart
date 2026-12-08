import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'song.dart';

/// Único punto de control de la reproducción.
///
/// Expone el `AudioHandler` estándar (para notificación, auriculares y bloqueo
/// de pantalla en Android) y, además, notificadores simples para que la UI sepa
/// en qué posición va la canción y qué modos de aleatorio/repetición están
/// activos.
class AppAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  AppAudioHandler() {
    _init();
  }

  /// Ecualizador nativo de Android (bandas reales del dispositivo).
  final equalizer = AndroidEqualizer();

  /// Refuerzo de volumen tipo "amplificador" (ganancia en dB).
  final loudnessEnhancer = AndroidLoudnessEnhancer();

  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [loudnessEnhancer, equalizer],
    ),
  );

  final position = ValueNotifier<Duration>(Duration.zero);
  final duration = ValueNotifier<Duration?>(null);
  final repeatMode = ValueNotifier(AudioServiceRepeatMode.none);
  final shuffleMode = ValueNotifier(AudioServiceShuffleMode.none);
  final equalizerEnabled = ValueNotifier<bool>(false);
  final amplifierGain = ValueNotifier<double>(0);

  List<double> _equalizerGains = List<double>.filled(5, 0);

  Future<void> _init() async {
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      try {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());
      } catch (_) {
        // Si el sistema no permite configurar la sesión, la reproducción
        // directa con just_audio sigue funcionando.
      }
    }

    _player.currentIndexStream.listen((index) {
      if (index != null && index < queue.value.length) {
        mediaItem.add(queue.value[index]);
      }
    });

    _player.positionStream.listen((value) {
      position.value = value;
      _publishState();
    });

    _player.durationStream.listen((value) {
      duration.value = value;
      final current = mediaItem.value;
      if (current != null && value != null) {
        mediaItem.add(current.copyWith(duration: value));
      }
    });

    _player.playerStateStream.listen((_) => _publishState());
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed &&
          _player.loopMode == LoopMode.off &&
          queue.value.isNotEmpty) {
        // Fin de la lista: sin esto `playing` sigue en true y el botón de
        // reproducir no hace nada.
        unawaited(_rewindQueue());
      }
    });
  }

  Future<void> _rewindQueue() async {
    await _player.pause();
    final order = _player.effectiveIndices;
    await _player.seek(
      Duration.zero,
      index: order.isEmpty ? 0 : order.first,
    );
  }

  /// Reemplaza la cola completa. Se llama sólo cuando la biblioteca cambia.
  Future<void> replaceQueue(List<Song> songs) async {
    if (songs.isEmpty) {
      await _player.stop();
      await _player.clearAudioSources();
      queue.add(<MediaItem>[]);
      mediaItem.add(null);
      position.value = Duration.zero;
      duration.value = null;
      playbackState.add(PlaybackState(processingState: AudioProcessingState.idle));
      return;
    }

    final currentId = mediaItem.value?.id;
    final items = songs.map(_toMediaItem).toList(growable: false);
    final sameSongs = listEquals(
      queue.value.map((item) => item.id).toList(),
      songs.map((song) => song.id).toList(),
    );
    if (sameSongs && queue.value.isNotEmpty) {
      // Sólo cambiaron etiquetas: no reiniciar la canción en curso.
      queue.add(items);
      final currentIndex = items.indexWhere((item) => item.id == currentId);
      if (currentIndex >= 0) mediaItem.add(items[currentIndex]);
      _publishState();
      return;
    }

    final keepIndex = songs.indexWhere((song) => song.id == currentId);
    final sources = songs
        .map((song) => AudioSource.uri(_uriFor(song.path)))
        .toList(growable: false);

    final index = keepIndex >= 0 ? keepIndex : 0;
    // Si la canción en curso sigue en la lista, continúa donde iba.
    final resumeAt = keepIndex >= 0 ? _player.position : Duration.zero;

    // La cola se publica antes de cargar: un archivo ilegible no debe dejar la
    // biblioteca vacía ni impedir que arranque la app.
    queue.add(items);
    mediaItem.add(items[index]);
    try {
      await _player.setAudioSources(
        sources,
        initialIndex: index,
        initialPosition: resumeAt,
      );
    } catch (error) {
      debugPrint('No se pudo cargar la cola: $error');
    }
    _publishState();
  }

  /// Actualiza título/artista en la cola sin reiniciar la reproducción.
  void updateSong(Song song) {
    final items = List<MediaItem>.from(queue.value);
    final index = items.indexWhere((item) => item.id == song.id);
    if (index < 0) return;
    final updated =
        _toMediaItem(song).copyWith(duration: items[index].duration);
    items[index] = updated;
    queue.add(items);
    final current = mediaItem.value;
    if (current?.id == song.id) {
      mediaItem.add(updated.copyWith(duration: current?.duration));
    }
  }

  MediaItem _toMediaItem(Song song) => MediaItem(
        id: song.id,
        title: song.title,
        artist: song.artist,
        album: song.album,
        artUri: song.artUri.isEmpty ? null : Uri.tryParse(song.artUri),
      );

  Uri _uriFor(String path) {
    if (path.startsWith('content://') || path.startsWith('file://')) {
      return Uri.parse(path);
    }
    return Uri.file(path);
  }

  void _publishState() {
    final playing = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: <MediaControl>[
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const <MediaAction>{
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const <int>[0, 1, 2],
      processingState: _mapProcessingState(_player.processingState),
      playing: playing,
      updatePosition: position.value,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
    ));
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  @override
  Future<void> play() async {
    unawaited(_applyEqualizerGains());
    unawaited(_applyAmplifierGain());
    await _player.play();
  }

  /// Parámetros reales del ecualizador. Requiere que el reproductor esté activo.
  Future<AndroidEqualizerParameters?> equalizerParameters() async {
    if (!Platform.isAndroid) return null;
    try {
      return await equalizer.parameters.timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    equalizerEnabled.value = enabled;
    if (!Platform.isAndroid) return;
    try {
      await equalizer.setEnabled(enabled);
    } catch (_) {
      // Algunos dispositivos no permiten activarlo sin reproducción activa.
    }
  }

  /// Guarda las ganancias y las aplica en cuanto el efecto esté activo.
  Future<void> setEqualizerGains(List<double> gains) async {
    _equalizerGains = List<double>.from(gains);
    await _applyEqualizerGains();
  }

  Future<void> setAmplifierGain(double gainDb) async {
    amplifierGain.value = gainDb;
    await _applyAmplifierGain();
  }

  Future<void> _applyAmplifierGain() async {
    if (!Platform.isAndroid) return;
    try {
      await loudnessEnhancer.setTargetGain(amplifierGain.value);
    } catch (_) {
      // El dispositivo puede no soportar refuerzo de volumen.
    }
  }

  Future<void> _applyEqualizerGains() async {
    if (!Platform.isAndroid) return;
    final params = await equalizerParameters();
    if (params == null) return;
    for (var i = 0; i < params.bands.length; i++) {
      final gain = i < _equalizerGains.length ? _equalizerGains[i] : 0;
      final limited =
          gain.clamp(params.minDecibels, params.maxDecibels).toDouble();
      try {
        await params.bands[i].setGain(limited);
      } catch (_) {
        // Banda no disponible en este dispositivo.
      }
    }
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    playbackState.add(PlaybackState(processingState: AudioProcessingState.idle));
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < queue.value.length) {
      await _player.seek(Duration.zero, index: index);
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    this.repeatMode.value = repeatMode;
    await _player.setLoopMode(switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all => LoopMode.all,
      _ => LoopMode.off,
    });
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    this.shuffleMode.value = shuffleMode;
    await _player.setShuffleModeEnabled(shuffleMode == AudioServiceShuffleMode.all);
  }
}
