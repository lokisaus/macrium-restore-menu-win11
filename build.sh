#!/usr/bin/env bash
# Compiles, packs and signs with a NEW certificate (Linux).
# Requires: ziglang (pip), openssl, osslsigncode and makemsix
# (github.com/microsoft/msix-packaging, built with --pack).
set -euo pipefail
cd "$(dirname "$0")"
MAKEMSIX="${MAKEMSIX:-makemsix}"
NAME=MacriumRestoreMenu
mkdir -p build
W="$(mktemp -d build/XXXXXX)"
cp -r package "$W/pkg"

python3 -m ziglang c++ -target x86_64-windows-gnu -shared -O2 -s -fno-exceptions -fno-rtti \
  -o "$W/MacriumRestore.dll" src/restore.cpp src/restore.def \
  -lole32 -loleaut32 -lshell32 -lshlwapi -luser32 -luuid
python3 -m ziglang cc -target x86_64-windows-gnu -O2 -s -Wl,--subsystem,windows -o "$W/Stub.exe" src/stub.c

openssl req -x509 -newkey rsa:3072 -sha256 -days 3650 -nodes \
  -keyout "$W/key.pem" -out "$W/cert.pem" -subj "/CN=$NAME" \
  -addext "basicConstraints=critical,CA:FALSE" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=codeSigning"
sign() { osslsigncode sign -h sha256 -certs "$W/cert.pem" -key "$W/key.pem" -in "$1" -out "$2"; }

sign "$W/MacriumRestore.dll" "$W/pkg/MacriumRestore.dll"
sign "$W/Stub.exe" "$W/pkg/Stub.exe"
"$MAKEMSIX" pack -d "$W/pkg" -p "$W/unsigned.msix"
sign "$W/unsigned.msix" "$W/$NAME.msix"
shred -u "$W/key.pem"   # the key must never be kept or published

openssl x509 -in "$W/cert.pem" -outform DER -out "$W/$NAME.cer"
THUMB="$(openssl x509 -in "$W/cert.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)"
cp "$W/$NAME.msix" "$W/$NAME.cer" dist/
sed -i "s/^\(\$Thumb = '\)[0-9A-F]*'/\1$THUMB'/" dist/Install.ps1
echo "OK. Thumbprint: $THUMB"
echo "When the package changes, raise Version in package/AppxManifest.xml."
