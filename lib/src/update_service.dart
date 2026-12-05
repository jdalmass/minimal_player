import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'constants.dart';

/// Información de una versión publicada.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.apkUrl,
    this.notes,
  });

  final String version;
  final String apkUrl;
  final String? notes;

  bool get isNewer => _compare(version, appVersion) > 0;
}

/// Consulta una URL configurable y descarga el APK de una versión nueva.
///
/// La URL puede apuntar a un JSON con `version`, `url` y `notes`, o
/// directamente a un archivo `.apk`.
class UpdateService {
  final http.Client _client = http.Client();

  Future<UpdateInfo> check(String url) async {
    final uri = Uri.parse(url.trim());
    if (!uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('La URL debe empezar por http:// o https://');
    }

    final response = await _client.get(uri).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('El servidor respondió ${response.statusCode}');
    }

    final body = response.body.trim();
    if (body.startsWith('{')) {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final version = decoded['version']?.toString() ?? '';
      final apk = decoded['url']?.toString() ?? decoded['apk']?.toString() ?? '';
      if (version.isEmpty || apk.isEmpty) {
        throw const FormatException('El JSON necesita "version" y "url"');
      }
      return UpdateInfo(
        version: version,
        apkUrl: uri.resolve(apk).toString(),
        notes: decoded['notes']?.toString(),
      );
    }

    return UpdateInfo(version: '', apkUrl: uri.toString());
  }

  /// Descarga el APK a la carpeta temporal de la app y devuelve la ruta.
  Future<String> downloadApk(
    String url, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final uri = Uri.parse(url);
    final request = http.Request('GET', uri);
    final response = await _client.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('El servidor respondió ${response.statusCode}');
    }

    final file = File('${Directory.systemTemp.path}/minimal_player_update.apk');
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, response.contentLength);
      }
    } finally {
      await sink.close();
    }
    if (received == 0) throw const HttpException('El APK descargado está vacío');
    return file.path;
  }

  void dispose() => _client.close();
}

/// Compara versiones tipo `1.2.3+4`. Devuelve -1, 0 o 1.
int _compare(String a, String b) {
  List<int> parts(String value) => value
      .split(RegExp(r'[.+]'))
      .map((part) => int.tryParse(part.trim()) ?? 0)
      .toList();
  final left = parts(a);
  final right = parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l < r ? -1 : 1;
  }
  return 0;
}
