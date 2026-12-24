#!/usr/bin/env bash
# Simula (sin tocar nada) un merge de cada rama remota contra la rama base
# y avisa cuáles tendrían conflictos y en qué archivos.
#
# Uso:  bash .github/scripts/check_branch_conflicts.sh [rama-base]
# Sale con código 1 si alguna rama tiene conflictos (así el workflow queda en rojo
# y GitHub te envía un correo).
set -uo pipefail

BASE="${1:-main}"
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"

git fetch --quiet --prune origin

if ! git rev-parse --verify --quiet "origin/$BASE" > /dev/null; then
  echo "No existe la rama base origin/$BASE" >&2
  exit 2
fi

{
  echo "## Ramas contra \`$BASE\`"
  echo
  echo "| Rama | Adelante | Atrás | Resultado |"
  echo "|---|---|---|---|"
} >> "$SUMMARY"

con_conflicto=0

while read -r ref; do
  rama="${ref#refs/remotes/origin/}"
  [ "$rama" = "HEAD" ] && continue
  [ "$rama" = "$BASE" ] && continue

  # atrás = commits que tiene la base y la rama no; adelante = commits propios de la rama
  read -r atras adelante < <(git rev-list --left-right --count "origin/$BASE...origin/$rama")

  if [ "$adelante" -eq 0 ]; then
    resultado="✅ no tiene cambios propios (ya está dentro de $BASE)"
  elif salida=$(git merge-tree --write-tree --name-only --no-messages "origin/$BASE" "origin/$rama" 2>&1); then
    resultado="✅ se fusiona sin conflictos"
  else
    codigo=$?
    if [ "$codigo" -eq 1 ]; then
      # La primera línea es un id interno; las siguientes son los archivos en conflicto.
      archivos=$(echo "$salida" | tail -n +2 | grep -v '^$' | sed 's/.*/`&`/' | paste -sd ',' - | sed 's/,/, /g')
      resultado="❌ conflicto en: $archivos"
      con_conflicto=$((con_conflicto + 1))
      echo "::warning title=Conflicto con $BASE::La rama $rama tiene conflictos en: $archivos"
    else
      resultado="⚠️ no se pudo comprobar"
    fi
  fi

  echo "| \`$rama\` | $adelante | $atras | $resultado |" >> "$SUMMARY"
  echo "$rama (adelante $adelante, atrás $atras): $resultado"
done < <(git for-each-ref --format='%(refname)' refs/remotes/origin)

echo
if [ "$con_conflicto" -gt 0 ]; then
  echo "$con_conflicto rama(s) con conflictos contra $BASE."
  exit 1
fi
echo "Ninguna rama tiene conflictos contra $BASE."
