#!/usr/bin/env bash
# Builds loader/ -> dist/LCVRLoader.dll with the .NET SDK container (podman or docker).
# Needs the game installed with BepInEx: the game's DLLs are only referenced, never shipped.
set -euo pipefail
cd "$(dirname "$0")"
GAME="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Lethal Company}"
M="$GAME/Lethal Company_Data/Managed"; C="$GAME/BepInEx/core"
RUNTIME=$(command -v podman || command -v docker) || { echo "podman or docker is needed" >&2; exit 1; }
B=$(mktemp -d); trap 'rm -rf "$B"' EXIT
mkdir -p "$B/ref" dist
cp loader/Loader.cs loader/LCVRLoader.csproj "$B/"
cp "$C"/{BepInEx,0Harmony}.dll "$B/ref/"
for d in UnityEngine UnityEngine.CoreModule UnityEngine.UIModule UnityEngine.PhysicsModule UnityEngine.JSONSerializeModule \
         Unity.Netcode.Runtime Facepunch.Steamworks.Win64 Unity.TextMeshPro Assembly-CSharp; do cp "$M/$d.dll" "$B/ref/"; done
"$RUNTIME" run --rm -v "$B:/src:Z" -w /src mcr.microsoft.com/dotnet/sdk:8.0 dotnet build -c Release -o out -nologo -v q
cp "$B/out/LCVRLoader.dll" dist/
sha256sum dist/LCVRLoader.dll
