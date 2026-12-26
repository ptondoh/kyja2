#!/usr/bin/env bash
# Importe, sous Linux, la conversation Claude Code exportée depuis Windows (deploy/exporter-contexte-claude.ps1).
# Usage, depuis la racine du projet (là où vous lancerez « claude ») :
#     bash deploy/importer-contexte-claude.sh /chemin/vers/claude-contexte.tar.gz
# Ensuite : « claude --resume » dans ce dossier, et choisir la conversation.
set -euo pipefail
ARCHIVE="${1:?Indiquez le fichier archive, par exemple : bash deploy/importer-contexte-claude.sh claude-contexte.tar.gz}"
[ -f "$ARCHIVE" ] || { echo "Fichier introuvable : $ARCHIVE"; exit 1; }
PROJET="$(pwd -P)"
NOM="$(printf '%s' "$PROJET" | sed 's/[^A-Za-z0-9]/-/g')"   # même règle que Claude Code : /home/vous/kyja -> -home-vous-kyja
DEST="$HOME/.claude/projects/$NOM"
mkdir -p "$DEST"
tar -xzf "$ARCHIVE" -C "$DEST"
echo "Conversation importée dans $DEST"
ls "$DEST" | sed 's/^/   /'
echo "Lancez maintenant : claude --resume   (depuis $PROJET)"
