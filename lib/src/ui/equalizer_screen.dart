import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../audio_handler.dart';
import '../library_store.dart';

const _presets = <String, List<double>>{
  'Alto y fuerte': [10, 8, 5, 8, 10],
  'Plano': [0, 0, 0, 0, 0],
  'Bajos': [8, 5, 1, -1, -2],
  'Vocales': [-2, 1, 5, 4, 0],
  'Agudos': [-2, -1, 2, 6, 8],
  'Rock': [6, 2, -2, 2, 6],
  'Pop': [3, 4, 1, 3, 4],
  'Jazz': [4, 2, 0, 3, 5],
  'Clásica': [5, 3, -1, 4, 6],
};

/// Ecualizador nativo de Android con presets y bandas ajustables.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({
    super.key,
    required this.handler,
    required this.store,
  });

  final AppAudioHandler handler;
  final LibraryStore store;

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  AndroidEqualizerParameters? _params;
  late List<double> _gains;
  late bool _enabled;
  late double _ampGain;
  bool _loadingParams = true;

  static const _defaultFrequencies = <double>[60, 230, 910, 3600, 14000];

  @override
  void initState() {
    super.initState();
    _gains = widget.store.loadEqualizerGains();
    _enabled = widget.store.loadEqualizerEnabled();
    _ampGain = widget.store.loadAmplifierGain();
    _loadParams();
  }

  Future<void> _loadParams() async {
    final params = await widget.handler.equalizerParameters();
    if (!mounted) return;
    setState(() {
      _params = params;
      _loadingParams = false;
      final count = params?.bands.length ?? _defaultFrequencies.length;
      if (_gains.length != count) {
        _gains = List<double>.generate(
          count,
          (index) => index < _gains.length ? _gains[index] : 0,
        );
      }
    });
  }

  Future<void> _save() async {
    await widget.store.saveEqualizerGains(_gains);
    await widget.store.saveEqualizerEnabled(_enabled);
    await widget.handler.setEqualizerEnabled(_enabled);
    await widget.handler.setEqualizerGains(_gains);
    await widget.store.saveAmplifierGain(_ampGain);
    await widget.handler.setAmplifierGain(_ampGain);
  }

  double get _min => _params?.minDecibels ?? -15;
  double get _max => _params?.maxDecibels ?? 15;

  String _label(int index) {
    final hz = _params != null && index < _params!.bands.length
        ? _params!.bands[index].centerFrequency
        : _defaultFrequencies[index % _defaultFrequencies.length];
    return hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)} kHz' : '${hz.round()} Hz';
  }

  @override
  Widget build(BuildContext context) {
    final count = _params?.bands.length ?? _defaultFrequencies.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Ecualizador')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SwitchListTile(
            title: const Text('Activar ecualizador'),
            subtitle: const Text('Se aplica a la reproducción en Android'),
            value: _enabled,
            onChanged: Platform.isAndroid
                ? (value) {
                    setState(() => _enabled = value);
                    _save();
                  }
                : null,
          ),
          if (!Platform.isAndroid)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'El ecualizador nativo sólo está disponible en Android.',
              ),
            ),
          if (_loadingParams && Platform.isAndroid)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (Platform.isAndroid && _params == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Reproduce una canción para cargar las bandas reales del '
                'dispositivo. Los ajustes se guardarán y se aplicarán '
                'automáticamente.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Amplificador (ganancia)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ListTile(
            title: Text('${_ampGain.toStringAsFixed(1)} dB'),
            subtitle: Slider(
              min: 0,
              max: 20,
              divisions: 40,
              label: '${_ampGain.toStringAsFixed(1)} dB',
              value: _ampGain,
              onChanged: (value) => setState(() => _ampGain = value),
              onChangeEnd: (_) => _save(),
            ),
          ),
          Text(
            'Bandas',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (var i = 0; i < count; i++)
            ListTile(
              title: Text(_label(i)),
              subtitle: Slider(
                min: _min,
                max: _max,
                divisions: ((_max - _min) * 2).round(),
                label: '${_gains[i].toStringAsFixed(1)} dB',
                value: _gains[i].clamp(_min, _max),
                onChanged: (value) => setState(() => _gains[i] = value),
                onChangeEnd: (_) => _save(),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Presets',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in _presets.entries)
                ActionChip(
                  label: Text(entry.key),
                  onPressed: () {
                    setState(() {
                      _gains = List<double>.generate(
                        count,
                        (index) => (entry.value[index % entry.value.length]
                                .clamp(_min, _max)),
                      );
                    });
                    _save();
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () {
              setState(() => _gains = List<double>.filled(count, 0));
              _save();
            },
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Restablecer'),
          ),
        ],
      ),
    );
  }
}
