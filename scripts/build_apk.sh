#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# En esta red dl.google.com responde 404 por IPv4 y 200 por IPv6.
# Forzar IPv6 en la JVM evita que Gradle falle al descargar Android Gradle Plugin.
export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Djava.net.preferIPv6Addresses=true"

flutter build apk --release

echo "APK: build/app/outputs/flutter-apk/app-release.apk"
