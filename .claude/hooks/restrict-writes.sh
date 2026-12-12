#!/usr/bin/env bash
# restrict-writes.sh — PreToolUse hook que limita las rutas que un subagente puede escribir.
#
# Uso (desde el frontmatter de un subagente, exec form):
#   bash "${CLAUDE_PROJECT_DIR}/.claude/hooks/restrict-writes.sh" allow 'docs/product/*' 'docs/handoffs/*'
#   bash "${CLAUDE_PROJECT_DIR}/.claude/hooks/restrict-writes.sh" deny  'docs/product/*' '.claude/*'
#
#   allow: solo se permite escribir en rutas que coinciden con algún patrón.
#   deny:  se permite escribir en cualquier ruta del proyecto salvo las que coinciden.
#
#   En modo allow, los patrones que siguen a '--except' se bloquean aunque
#   coincidan con un patrón permitido:
#     ... allow 'docs/product/*' --except 'docs/product/vision.md'
#
# Los patrones son globs de bash relativos a la raíz del proyecto; `*` también
# coincide con `/`, por lo que 'docs/product/*' cubre subcarpetas.
#
# Política: fail-closed. Si no se puede leer la entrada o resolver la ruta, se bloquea.
# Siempre se bloquean escrituras fuera del proyecto.
# Exit 2 = bloquear (el mensaje de stderr vuelve al agente). Exit 0 = sin objeción
# (sigue el flujo normal de permisos de Claude Code).
#
# Limitación conocida: este hook cubre Write, Edit y NotebookEdit. No intercepta
# archivos creados mediante Bash; los agentes con Bash dependen además de las
# reglas de permisos y de la revisión del coordinador.

set -u

block() {
  echo "Bloqueado por política de agentes: $1" >&2
  exit 2
}

mode="${1:-}"
[ "$mode" = "allow" ] || [ "$mode" = "deny" ] || block "modo de hook inválido ('$mode'). Revisá la configuración del agente."
shift
[ "$#" -gt 0 ] || block "el hook no recibió patrones de rutas."

input="$(cat)" || block "no se pudo leer la entrada del hook."

extract_path() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -er '.tool_input.file_path // .tool_input.notebook_path // empty' 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -I -c '
import json, sys
try:
    ti = json.load(sys.stdin).get("tool_input") or {}
except Exception:
    sys.exit(1)
p = ti.get("file_path") or ti.get("notebook_path")
if not p:
    sys.exit(1)
sys.stdout.write(p)
'
  else
    return 1
  fi
}

target="$(extract_path)" || block "no se pudo determinar la ruta destino (se requiere jq o python3)."
[ -n "$target" ] || block "ruta destino vacía."

project_dir="${CLAUDE_PROJECT_DIR:-}"
[ -n "$project_dir" ] || block "CLAUDE_PROJECT_DIR no está definido."

# Normalizar sin requerir que el archivo exista (resuelve '..' y symlinks existentes).
case "$target" in
  /*) abs="$target" ;;
  *)  abs="$project_dir/$target" ;;
esac
# `realpath -m` existe solo en GNU coreutils (no en macOS); si falla, se usa python3.
normalize_path() {
  local out
  if out="$(realpath -m -- "$1" 2>/dev/null)" && [ -n "$out" ]; then
    printf '%s' "$out"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I -c 'import os, sys; sys.stdout.write(os.path.realpath(sys.argv[1]))' "$1" 2>/dev/null
  else
    return 1
  fi
}

abs="$(normalize_path "$abs")" && [ -n "$abs" ] || block "no se pudo normalizar la ruta '$target'."
root="$(normalize_path "$project_dir")" && [ -n "$root" ] || block "no se pudo normalizar la raíz del proyecto."

case "$abs" in
  "$root"/*) rel="${abs#"$root"/}" ;;
  *) block "'$target' está fuera del proyecto." ;;
esac

patterns=()
exceptions=()
in_except=0
for arg in "$@"; do
  if [ "$arg" = "--except" ]; then in_except=1; continue; fi
  if [ "$in_except" -eq 1 ]; then exceptions+=("$arg"); else patterns+=("$arg"); fi
done
[ "${#patterns[@]}" -gt 0 ] || block "el hook no recibió patrones de rutas."

for pattern in "${exceptions[@]+"${exceptions[@]}"}"; do
  # shellcheck disable=SC2053  # se busca coincidencia de glob a propósito
  if [[ "$rel" == $pattern ]]; then
    block "'$rel' es un documento reservado para este agente. Si el cambio es necesario, devolvelo como propuesta al coordinador."
  fi
done

matches=1
for pattern in "${patterns[@]}"; do
  # shellcheck disable=SC2053  # se busca coincidencia de glob a propósito
  if [[ "$rel" == $pattern ]]; then
    matches=0
    break
  fi
done

if [ "$mode" = "allow" ]; then
  [ "$matches" -eq 0 ] || block "este agente no puede escribir en '$rel'. Rutas permitidas: ${patterns[*]}. Si el cambio es necesario, devolvelo como propuesta al coordinador."
else
  [ "$matches" -ne 0 ] || block "este agente no puede escribir en '$rel' (ruta reservada). Si el cambio es necesario, devolvelo como propuesta al coordinador."
fi

exit 0
