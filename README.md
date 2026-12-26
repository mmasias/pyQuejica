# pyQuejica (a.k.a. *The Whiner Project*)

Customize the *thinking labels* of Claude Code and Vibe, Mistral's CLI: those status messages that appear while the model is reasoning or executing tools. It replaces them with your own expressive verbs and phrases.

The sections below cover Claude Code; for Vibe, see [Vibe (Mistral)](#vibe-mistral).

<div align=center>

|![](images/maldiciendo.jpeg)|![](images/rezando.jpeg)<br>![](images/sudando.jpeg)|![](images/Firibicundiando.jpeg)|
|-|-|-|

</div>

The name comes from **Proyecto Quejica** (Project Whiner): the original idea of giving automatic vacuum cleaners a voice so they would clean while complaining.

## Requirements

- Claude Code installed (`claude`), accessible in your PATH.
- Python 3 (for `install.sh` and `sync-spinner-verbs.sh`).

## Installation

```bash
./install.sh
```

Registers a `SessionStart` hook in `~/.claude/settings.json` that runs `sync-spinner-verbs.sh` on every Claude Code startup. Safe to re-run: if the repo moves to a different path, it updates the hook.

## Usage

No action needed after installation: the hook syncs `verbs.txt` into the native `spinnerVerbs` setting of `~/.claude/settings.json` on every startup. Claude Code watches `settings.json` and hot-reloads its configuration, so new verbs apply even to sessions that are already open.

Manual sync:
```bash
./sync-spinner-verbs.sh
```

## Customization

Edit `verbs.txt` (one verb or phrase per line). New verbs go at the top of the file. The hook picks them up on the next startup; `sync-spinner-verbs.sh` applies them immediately.

## How it works

Claude Code reads the `spinnerVerbs` setting from `~/.claude/settings.json` (`mode: replace` uses only your verbs; `mode: append` adds them to the stock ones). `sync-spinner-verbs.sh` regenerates that setting from `verbs.txt` whenever they differ. Since this is configuration rather than a binary patch, it survives Claude Code updates.

## Vibe (Mistral)

Vibe is French, so it whines with an accent: `verbsVibe.txt` doesn't translate `verbs.txt`, it performs it.

```bash
./installVibe.sh              # patches Vibe and registers the hook
./installVibe.sh --uninstall  # undoes both
./verbsVibe.sh                # applies verbsVibe.txt manually
./verbsVibe.sh --status       # shows the current state
./verbsVibe.sh --restore      # restores the original binary
```

Uses its own list, `verbsVibe.txt` (one phrase per line), independent of `verbs.txt`. Requires Linux x86-64, Python 3.11 or later and Vibe installed with `uv tool`. Tested with Vibe 3.2.9.

Vibe has no equivalent to the `spinnerVerbs` setting: its interface is a Rust binary (`vibe-rs`) with the phrases compiled in. It ships a function, `easter_eggs::hatch`, that replaces "Thinking" or "Generating" with a phrase of its own ("Petting le chat", "Oui oui baguette") 10% of the time. `verbsVibe.sh` swaps it for one that always does so and picks from `verbsVibe.txt`. Other labels are left alone.

- New verbs show up the next time Vibe starts, not in sessions that are already open.
- Updating Vibe erases the patch. The `session_start` hook in `~/.vibe/hooks.toml` reapplies it when the first message is sent: that first session shows the stock phrases, the next one shows pyQuejica's.
- The function is located by its symbol, not by a fixed position. If a future version changes it, the script says so and modifies nothing.
- The original bytes are kept inside the patched binary itself; `--restore` returns it to its exact original state and checks it against the published hash.

## Legacy methods

The scripts in `deprecated/` are pyQuejica's original mechanism. They are kept as a reference and as a fallback in case the native Claude Code setting disappears in the future.

### patch_claude_verbs.py

Patched the gerund array directly in the Claude Code bundle (`cli.js`) or the ELF binary. Required manual execution after every Claude Code update. Became obsolete when Claude Code introduced the native `spinnerVerbs` setting.

Supports `--restore` to undo the patch and `--status` to inspect the current state.

### patch_gemini_verbs.py / parchar-llm.sh

The Gemini CLI bundle is split into chunks. The script searched for specific tool strings ("Thinking", "Searching the web") and replaced them with versions that have more personality. The structural problem: every `npm update` overwrites the bundle and erases the patch. There is no native equivalent in Gemini CLI to Claude Code's `spinnerVerbs`.

---

> *pyQuejica is a divertimento, nothing more, made with affection for the models and for the long-suffering users who are learning to deal with such curious artifacts.*
