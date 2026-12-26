#!/bin/bash
# Instala pyQuejica para Vibe (la CLI de Mistral) en esta maquina:
#   1. Parchea vibe-rs con verbsVibe.txt (ver verbsVibe.sh).
#   2. Registra un hook session_start en ~/.vibe/hooks.toml que repite el
#      parche cuando Vibe se actualiza o cambia verbsVibe.txt.
# Idempotente: re-ejecutar actualiza el hook si el repo cambio de ruta.
#
# Uso: installVibe.sh [--uninstall]
set -euo pipefail

REPO=$(dirname "$(realpath "$0")")
SCRIPT="$REPO/verbsVibe.sh"
HOOKS="${VIBE_HOME:-$HOME/.vibe}/hooks.toml"
ACCION="${1:-}"

case "$ACCION" in
    '')          chmod +x "$SCRIPT"; "$SCRIPT" ;;
    --uninstall) "$SCRIPT" --restore ;;
    *)           echo "Uso: $0 [--uninstall]" >&2; exit 2 ;;
esac

# El hook va despues del parche: si esta version de Vibe no es compatible,
# no queda registrado un hook que fallaria en cada arranque
python3 - "$SCRIPT" "$HOOKS" "$ACCION" <<'EOF'
import json, re, shlex, sys, tomllib
from pathlib import Path

INICIO, FIN = '# >>> pyQuejica >>>', '# <<< pyQuejica <<<'

script, accion = sys.argv[1], sys.argv[3]
# resolve(): si hooks.toml es un enlace simbolico, se escribe en su destino
ruta = Path(sys.argv[2]).resolve()
previo = ruta.read_text() if ruta.exists() else ''

# Se edita como texto para conservar los hooks y comentarios ajenos
nuevo = re.sub(rf'\n?^{re.escape(INICIO)}$.*?^{re.escape(FIN)}$\n?', '', previo,
               flags=re.M | re.S)
if accion != '--uninstall':
    if nuevo and not nuevo.endswith('\n'):
        nuevo += '\n'
    # json.dumps: una cadena JSON es tambien una cadena basica de TOML
    orden = json.dumps(shlex.quote(script), ensure_ascii=False)
    nuevo += f'''{chr(10) if nuevo else ''}{INICIO}
[[hooks]]
name = "pyquejica"
type = "session_start"
match = "startup"
command = {orden}
timeout = 30.0
description = "Sincroniza los verbos de pyQuejica"
{FIN}
'''

try:
    hooks = tomllib.loads(nuevo).get('hooks', [])
except tomllib.TOMLDecodeError as e:
    sys.exit(f'{ruta} no admite el hook, no se modifica: {e}')
if sum(h.get('name') == 'pyquejica' for h in hooks) != (accion != '--uninstall'):
    sys.exit(f'{ruta} tiene un hook "pyquejica" fuera de las marcas; retirarlo a mano')

if nuevo != previo:
    ruta.parent.mkdir(parents=True, exist_ok=True)
    permisos = ruta.stat().st_mode & 0o777 if ruta.exists() else 0o600
    tmp = ruta.with_suffix('.tmp')
    tmp.touch()
    tmp.chmod(permisos)
    tmp.write_text(nuevo)
    tmp.replace(ruta)
EOF

if [ "$ACCION" = --uninstall ]; then
    echo "Hook session_start retirado de $HOOKS"
else
    echo "Hook session_start registrado en $HOOKS"
    "$SCRIPT" --status
fi
