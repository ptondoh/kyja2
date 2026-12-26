# Exporte la conversation Claude Code de ce projet (et sa mémoire) dans une archive, pour la reprendre sous Linux.
# Usage (PowerShell, à la racine du projet) :   .\deploy\exporter-contexte-claude.ps1
# Résultat : claude-contexte.tar.gz dans le dossier courant. Attention : la conversation contient les mots de passe
# de test échangés pendant le développement ; ne partagez pas ce fichier.
$ErrorActionPreference = "Stop"
$projet = (Get-Location).Path
$nom = ($projet -replace "[^A-Za-z0-9]", "-")           # même règle que Claude Code pour nommer le dossier
$source = Join-Path $HOME ".claude\projects\$nom"
if (-not (Test-Path $source)) { throw "Dossier introuvable : $source (lancez ce script à la racine du projet)" }
$archive = Join-Path $projet "claude-contexte.tar.gz"
if (Test-Path $archive) { Remove-Item $archive }
tar -czf $archive -C $source .
if ($LASTEXITCODE -ne 0) { throw "La création de l'archive a échoué" }
"Créé : $archive ($([math]::Round((Get-Item $archive).Length / 1MB, 1)) Mo)"
"Copiez-le dans la machine Linux, puis : bash deploy/importer-contexte-claude.sh claude-contexte.tar.gz"
