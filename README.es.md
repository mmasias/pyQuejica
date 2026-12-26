# pyQuejica

Personaliza los *thinking labels* de Claude Code y de Vibe, la CLI de Mistral: esos textos que aparecen mientras el modelo razona o ejecuta herramientas. Los sustituye por verbos y mensajes propios.

Las secciones siguientes tratan de Claude Code; para Vibe, ver [Vibe (Mistral)](#vibe-mistral).

<div align=center>

|![](images/maldiciendo.jpeg)|![](images/rezando.jpeg)<br>![](images/sudando.jpeg)|![](images/Firibicundiando.jpeg)|
|-|-|-|

</div>

El nombre viene del **Proyecto Quejica**: la idea original de dotar a las aspiradoras automáticas de voz para que limpiaran quejándose.

## Requisitos

- Claude Code instalado (`claude`) y accesible en el PATH.
- Python 3 (para `install.sh` y `sync-spinner-verbs.sh`).

## Instalación

```bash
./install.sh
```

Registra un hook `SessionStart` en `~/.claude/settings.json` que ejecuta `sync-spinner-verbs.sh` en cada arranque de Claude Code. Re-ejecutable sin efectos secundarios: si el repo cambia de ruta, actualiza el hook.

## Uso

No requiere acción tras la instalación: el hook sincroniza `verbs.txt` con el setting nativo `spinnerVerbs` de `~/.claude/settings.json` en cada arranque. Claude Code vigila `settings.json` y recarga la configuración en caliente, así que los verbos nuevos se aplican incluso a las sesiones ya abiertas.

Sincronización manual:
```bash
./sync-spinner-verbs.sh
```

## Personalización

Edita `verbs.txt` (un verbo o frase por línea). Los nuevos van al principio del archivo. El hook los sincroniza en el siguiente arranque; `sync-spinner-verbs.sh` los aplica de inmediato.

## Cómo funciona

Claude Code lee el setting `spinnerVerbs` de `~/.claude/settings.json` (`mode: replace` usa solo los verbos propios; `mode: append` los añade a los de serie). `sync-spinner-verbs.sh` regenera ese setting desde `verbs.txt` cuando difieren. Al ser configuración y no parche del binario, sobrevive a las actualizaciones de Claude Code.

## Vibe (Mistral)

Vibe es francés, así que se queja con acento: `verbsVibe.txt` no traduce `verbs.txt`, lo interpreta.

```bash
./installVibe.sh              # parchea Vibe y registra el hook
./installVibe.sh --uninstall  # deshace ambas cosas
./verbsVibe.sh                # aplica verbsVibe.txt a mano
./verbsVibe.sh --status       # muestra el estado
./verbsVibe.sh --restore      # restaura el binario original
```

Usa su propia lista, `verbsVibe.txt` (una frase por línea), independiente de `verbs.txt`. Requiere Linux x86-64, Python 3.11 o posterior y Vibe instalado con `uv tool`. Probado con Vibe 3.2.9.

Vibe no tiene un setting equivalente a `spinnerVerbs`: la interfaz es un binario de Rust (`vibe-rs`) con las frases compiladas. Trae una función, `easter_eggs::hatch`, que el 10% de las veces cambia "Thinking" o "Generating" por una frase propia ("Petting le chat", "Oui oui baguette"). `verbsVibe.sh` la sustituye por otra que lo hace siempre y elige de `verbsVibe.txt`. El resto de etiquetas no cambia.

- Los verbos nuevos se ven en el siguiente arranque de Vibe, no en las sesiones abiertas.
- Actualizar Vibe borra el parche. El hook `session_start` de `~/.vibe/hooks.toml` lo repone al enviar el primer mensaje: esa primera sesión muestra las frases de serie y la siguiente ya las de pyQuejica.
- La función se localiza por su símbolo, no por una posición fija. Si una versión futura la cambia, el script avisa y no modifica nada.
- Los bytes originales se guardan dentro del propio binario parcheado; `--restore` lo devuelve a su estado exacto y lo comprueba con el hash publicado.

## Métodos históricos

Los scripts en `deprecated/` son el mecanismo original de pyQuejica. Se conservan como referencia y como red de seguridad si el setting nativo de Claude Code desapareciera en el futuro.

### patch_claude_verbs.py

Parcheaba el array de gerundios directamente en el bundle de Claude Code (`cli.js`) o en el binario ELF. Requería ejecutarse manualmente tras cada actualización. Quedó obsoleto cuando Claude Code introdujo el setting nativo `spinnerVerbs`.

Dispone de `--restore` para deshacer el parche y `--status` para inspeccionar el estado actual.

### patch_gemini_verbs.py / parchar-llm.sh

El bundle de Gemini CLI está dividido en chunks. El script buscaba cadenas específicas de herramientas ("Thinking", "Searching the web") y las reemplazaba con versiones con más personalidad. El problema estructural: cada `npm update` sobreescribe el bundle y borra el parche. No existe equivalente nativo en Gemini CLI al `spinnerVerbs` de Claude Code.

---

> *pyQuejica es un divertimento, sin más, con cariño a los modelos y a los sufridos usuarios que están aprendiendo a lidiar con tan curiosos artefactos.*
