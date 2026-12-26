#!/bin/bash
# Instala pyQuejica en esta maquina:
#   Registra un hook SessionStart en ~/.claude/settings.json que sincroniza
#   verbs.txt con el setting nativo spinnerVerbs de Claude Code en cada arranque.
# Idempotente: re-ejecutar actualiza el hook si el repo cambio de ruta.
set -euo pipefail

REPO=$(dirname "$(realpath "$0")")

chmod +x "$REPO/sync-spinner-verbs.sh"

SETTINGS="$HOME/.claude/settings.json"
HOOK_CMD="$REPO/sync-spinner-verbs.sh"
mkdir -p "$HOME/.claude"

python3 - "$HOOK_CMD" "$SETTINGS" <<'EOF'
import json, shlex, sys
from pathlib import Path

# El hook se ejecuta via shell: sin comillas, una ruta con espacios falla
hook_cmd = shlex.quote(sys.argv[1])
# resolve(): si settings.json es un enlace simbolico, se escribe en su destino
settings_path = Path(sys.argv[2]).resolve()

settings = json.loads(settings_path.read_text()) if settings_path.exists() else {}

def es_nuestro(hook):
    return hook.get('command', '').rstrip('\'"').endswith('sync-spinner-verbs.sh')

# Una entrada puede agrupar hooks ajenos: se retira solo el nuestro
session_start = []
for entry in settings.get('hooks', {}).get('SessionStart', []):
    hooks = entry.get('hooks', [])
    ajenos = [h for h in hooks if not es_nuestro(h)]
    if len(ajenos) == len(hooks):
        session_start.append(entry)
    elif ajenos:
        session_start.append({**entry, 'hooks': ajenos})

session_start.append({
    'hooks': [{
        'type': 'command',
        'command': hook_cmd,
        'timeout': 15,
        'statusMessage': 'Sincronizando verbos de pyQuejica'
    }]
})
settings.setdefault('hooks', {})['SessionStart'] = session_start

# Permisos antes que contenido: settings.json puede guardar tokens
permisos = settings_path.stat().st_mode & 0o777 if settings_path.exists() else 0o600
tmp = settings_path.with_suffix('.tmp')
tmp.touch()
tmp.chmod(permisos)
tmp.write_text(json.dumps(settings, indent=2, ensure_ascii=False) + '\n')
tmp.replace(settings_path)
EOF

echo "Hook SessionStart registrado: $HOOK_CMD"

"$REPO/sync-spinner-verbs.sh"
echo "spinnerVerbs sincronizado desde $REPO/verbs.txt"
