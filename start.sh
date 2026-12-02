#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
./server.sh

desktop_file="$HOME/.local/share/applications/brave-bbmkmhphghkpmifejfjioolopfdeeijc-Default.desktop"
if [[ -f "$desktop_file" ]] && command -v gtk-launch >/dev/null 2>&1; then
  gtk-launch "brave-bbmkmhphghkpmifejfjioolopfdeeijc-Default" >/dev/null 2>&1 &
elif command -v xdg-open >/dev/null 2>&1; then
  xdg-open "http://localhost:8080" >/dev/null 2>&1 &
fi
