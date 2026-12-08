import 'dart:io';

import 'package:flutter/material.dart';

import '../constants.dart';
import '../library_store.dart';
import '../media_store.dart';
import '../update_service.dart';

/// Pantalla de actualizaciones con URL configurable.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key, required this.store});

  final LibraryStore store;

  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  final _service = UpdateService();
  final _media = MediaStoreService();
  final _controller = TextEditingController();

  bool _checking = false;
  bool _downloading = false;
  double? _progress;
  UpdateInfo? _info;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.store.loadUpdateUrl() ?? defaultUpdateUrl;
  }

  @override
  void dispose() {
    _controller.dispose();
    _service.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final url = _controller.text.trim();
    if (url.isEmpty) {
      _show('Escribe la URL de actualización.');
      return;
    }
    await widget.store.saveUpdateUrl(url);
    setState(() {
      _checking = true;
      _error = null;
      _info = null;
      _status = null;
    });

    try {
      final info = await _service.check(url);
      if (!mounted) return;
      setState(() {
        _info = info;
        _checking = false;
        if (info.version.isEmpty) {
          _status = 'APK disponible en la URL indicada.';
        } else if (info.isNewer) {
          _status = 'Hay una versión nueva: ${info.version}';
        } else {
          _status = 'Ya tienes la última versión (${info.version}).';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = 'No se pudo comprobar: $e';
      });
    }
  }

  Future<void> _update() async {
    final info = _info;
    if (info == null) return;
    if (!Platform.isAndroid) {
      _show('La instalación de APK sólo está disponible en Android.');
      return;
    }

    setState(() {
      _downloading = true;
      _progress = null;
      _error = null;
    });
    try {
      final path = await _service.downloadApk(
        info.apkUrl,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = total != null && total > 0 ? received / total : null;
          });
        },
      );
      await _media.installApk(path);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _status = 'Abriendo el instalador…';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'No se pudo actualizar: $e';
      });
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final canUpdate = _info != null && (_info!.version.isEmpty || _info!.isNewer);
    return Scaffold(
      appBar: AppBar(title: const Text('Actualizaciones')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Versión instalada',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        appVersion,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'URL de actualización',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: 'https://ejemplo.com/version.json o dirección.apk',
              border: OutlineInputBorder(),
              helperText:
                  'JSON con {"version":"1.2.0","url":"...apk","notes":"..."} '
                  'o un APK directo.',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _checking ? null : _check,
            icon: _checking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.update_rounded),
            label: const Text('Comprobar actualizaciones'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 20),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_status != null) ...[
            const SizedBox(height: 20),
            Text(
              _status!,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
          if (_info != null && _info!.notes != null) ...[
            const SizedBox(height: 8),
            Text(_info!.notes!),
          ],
          if (_progress != null) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
          ],
          if (canUpdate) ...[
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _downloading ? null : _update,
              icon: const Icon(Icons.download_rounded),
              label: _downloading
                  ? const Text('Descargando…')
                  : const Text('Actualizar'),
            ),
          ],
        ],
      ),
    );
  }
}
