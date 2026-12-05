/// Versión de la app. Mantener sincronizada con `version:` en pubspec.yaml.
const appVersion = '1.4.1';
const appBuild = 7;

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
