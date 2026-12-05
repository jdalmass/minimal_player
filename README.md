# Música — reproductor minimalista en Flutter

Reproductor de música local para **Android** (y escritorio Linux para pruebas),
escrito en Dart con Flutter. No depende de Poweramp ni de servicios externos.

## ¿Por qué no es una copia de Poweramp?

Poweramp es una app comercial de MaxMP: **su código fuente no es público**. En
GitHub sólo está [`maxmpz/powerampapi`](https://github.com/maxmpz/powerampapi),
que es la API para que otras apps se comuniquen con Poweramp, no el motor del
reproductor. Por eso este proyecto es una implementación original y
independiente, inspirada en la idea de "reproductor local sencillo".

## Funciones

- Biblioteca local persistida en `SharedPreferences` (no se borran tus archivos).
- Añadir varias canciones a la vez desde el selector del sistema.
- **Detectar carpetas con música** mediante `MediaStore`, o elegir cualquier
  carpeta con el selector del sistema. La carpeta elegida se recuerda y se
  **sincroniza al iniciar, al volver a la app y con el botón ⟳**: añade las
  canciones nuevas, quita las borradas y conserva tus etiquetas editadas.
- Pantalla de **Actualizaciones**: versión instalada, URL configurable,
  comprobación y descarga/instalación del APK. Acepta un JSON con
  `{"version":"1.2.0","url":"...apk","notes":"..."}` o un APK directo.
- Vistas para **visualizar la biblioteca por canción, artista, álbum y carpeta**
  (barra inferior, en ese orden).
- Reproducir / pausar, siguiente / anterior, barra de progreso con seek.
- Aleatorio y repetición (desactivada / toda la lista / una canción).
- **Carátulas de álbum reales** leídas de MediaStore; si no hay carátula se
  genera una imagen abstracta a partir del título.
- **Letras**: toca la carátula en el reproductor. Busca archivo `.lrc`/`.txt`
  junto a la canción, letra incrustada en la etiqueta ID3/Vorbis/MP4 y, si no
  hay, **descarga automáticamente** la letra de LRCLIB y la guarda en la canción
  (y en la app para funcionar sin conexión). También hay búsqueda manual.
- **Editor de etiquetas**: menú ⋮ de cada canción o icono de editar en el
  reproductor; modifica título, artista y álbum dentro del archivo cuando Android
  lo permite, y siempre en la biblioteca de la app.
- **Ecualizador nativo de Android** con las bandas reales del dispositivo,
  presets (incluido **Alto y fuerte**, Plano, Bajos, Vocales, Agudos, Rock, Pop,
  Jazz, Clásica), **ganancia del amplificador** y ajustes guardados. Se abre
  desde el menú ⋮ → Ecualizador.
- Cola de reproducción consultable desde el reproductor.
- Notificación y controles de bloqueo/auriculares en Android mediante
  `audio_service` + `audio_session`.
- Carátulas abstractas generadas a partir del título: sin imágenes ni descargas.
- Diseño Material 3, claro/oscuro según el sistema.

## Estructura

```
lib/
  main.dart                    arranque, init de audio_service y tema
  src/
    audio_handler.dart         cola, reproducción, modos y estado
    library_store.dart         persistencia de biblioteca, carpeta y URL
    media_store.dart           puente Android (MediaStore e instalación)
    update_service.dart        comprobación y descarga de actualizaciones
    song.dart                  modelo y parseo de "Artista - Título.mp3"
    ui/
      home_screen.dart         mini reproductor + vistas inferior
      grouped_view.dart        vistas por carpeta/artista/álbum
      equalizer_screen.dart    ecualizador Android + ganancia
      lyrics_screen.dart       letras LRC/TXT + descarga automática
      lyrics_service.dart      etiquetas incrustadas + LRCLIB + escritura
      tag_editor_screen.dart   editor de etiquetas
      folders_screen.dart      carpetas detectadas + selector
      updates_screen.dart      actualizaciones
      player_screen.dart       reproductor completo + cola
      widgets.dart             carátula y formato de tiempo
test/
  widget_test.dart             pruebas de modelos
packages/
  audio_service/               fork local (ver abajo)
```

## Compilar y ejecutar

```bash
flutter pub get
flutter test
flutter analyze

# Android (el script fuerza IPv6 para esta red; ver abajo)
./scripts/build_apk.sh
# El APK queda en build/app/outputs/flutter-apk/app-release.apk

# Escritorio Linux (para probar la UI sin móvil)
flutter run -d linux
```

## Nota de red

En esta máquina `dl.google.com` responde 404 por IPv4 y 200 por IPv6. Gradle no
heredaba el flag desde `gradle.properties`, así que `scripts/build_apk.sh`
exporta `JAVA_TOOL_OPTIONS=-Djava.net.preferIPv6Addresses=true` antes de
compilar. En una red normal, `flutter build apk --release` funciona directamente.

## Nota sobre `packages/audio_service`

Es una copia de `audio_service` 0.18.19 con una sola modificación: se quitó el
`buildscript` que fija AGP 9.0.1, porque en algunas redes
`dl.google.com` responde 404 por IPv4 y Gradle no podía descargar esa versión.
Así el plugin usa la misma versión de Android Gradle Plugin que la app. Si tu
entorno descarga AGP sin problema, puedes quitar `dependency_overrides` del
`pubspec.yaml` y usar la versión de pub.dev.

## Licencias

- Código de la app: propio.
- `just_audio`, `audio_service`, `audio_session`, `file_picker` y
  `shared_preferences`: paquetes open source bajo sus respectivas licencias.
- El fork local de `audio_service` mantiene la licencia original incluida en
  `packages/audio_service/LICENSE`.
