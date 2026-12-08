/// Versión de la app. Mantener sincronizada con `version:` en pubspec.yaml.
const appVersion = '1.4.2';
const appBuild = 8;

/// Dónde busca la app las versiones nuevas (se puede cambiar en Actualizaciones).
const defaultUpdateUrl =
    'https://github.com/jdalmass/minimal_player-releases/releases/latest/download/version.json';

const updateUrlKey = 'update_url';
const folderKey = 'music_folder';
const equalizerEnabledKey = 'eq_enabled';
const equalizerGainsKey = 'eq_gains';
const amplifierGainKey = 'amp_gain';

const audioExtensions = <String>{
  '.mp3', '.m4a', '.aac', '.flac', '.ogg', '.oga', '.opus', '.wav',
  '.wma', '.aiff', '.aif', '.mp4', '.m4b',
};

String extensionOf(String path) {
  final name = path.split(RegExp(r'[\\/]')).last;
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot).toLowerCase();
}

bool isAudioFile(String path) => audioExtensions.contains(extensionOf(path));
