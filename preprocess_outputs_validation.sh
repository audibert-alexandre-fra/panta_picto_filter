#!/bin/bash
# ---------------------------------------------------------------------------
# preprocess_outputs_validation.sh
#
# Version sans classification de preprocess_outputs.sh, sur les
# *_clean_dedup.json de outputs/ (sortie de clean.sh : nettoyés + dédupliqués) :
#   1. benoit_format_processing.py : validation LLM -> *_clean_dedup_annotated_filtered.json
#   2. découpage en chunks de 40k                   -> chunks_validated_clean_dedup/
#
# Les chunks vont dans un dossier séparé de chunks_validated/ (validation
# faite sur les fichiers bruts) pour ne pas mélanger les deux versions.
#
# La validation est sautée si son fichier de sortie existe déjà, donc on peut
# relancer le script après un crash sans tout refaire.
#
# Usage :
#   ./preprocess_outputs_validation.sh [outputs_dir] [model] [chunk_size]
#
#   $1 : dossier contenant les *_clean_dedup.json (par défaut: outputs)
#   $2 : modèle HF utilisé comme juge (par défaut: Qwen/Qwen3-32B)
#   $3 : taille des chunks (par défaut: 40000)
#
# L'étape 1 utilise vLLM : à lancer sur un noeud GPU.
# ---------------------------------------------------------------------------

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_DIR="$(cd "${1:-$ROOT_DIR/outputs}" && pwd)"
MODEL="${2:-Qwen/Qwen3-32B}"
CHUNK_SIZE="${3:-40000}"
CHUNK_DIR="$INPUT_DIR/chunks_validated_clean_dedup"

source "$ROOT_DIR/.venv/bin/activate"
# Les scripts utilisent des imports non qualifiés (from utils import ...)
cd "$ROOT_DIR/src/panta_picto_filter"

shopt -s nullglob
raw_files=("$INPUT_DIR"/*_clean_dedup.json)

if [[ ${#raw_files[@]} -eq 0 ]]; then
    echo "Erreur : aucun fichier *_clean_dedup.json dans '$INPUT_DIR' (lancer clean.sh d'abord)." >&2
    exit 1
fi

filtered_files=()
for raw in "${raw_files[@]}"; do
    filtered="${raw%.json}_annotated_filtered.json"

    echo "=== $(basename "$raw") ==="
    if [[ -f "$filtered" ]]; then
        echo "validation déjà faite : $(basename "$filtered")"
    else
        echo "validation LLM..."
        python3 benoit_format_processing.py "$raw" --model "$MODEL"
    fi
    filtered_files+=("$filtered")
done

echo "=== Découpage en chunks de $CHUNK_SIZE ==="
mkdir -p "$CHUNK_DIR"
python3 - "$CHUNK_DIR" "$CHUNK_SIZE" "${filtered_files[@]}" <<'EOF'
import json
import math
import sys
from pathlib import Path

output_dir = Path(sys.argv[1])
chunk_size = int(sys.argv[2])

for path in map(Path, sys.argv[3:]):
    base_name = path.name.removesuffix("_clean_dedup_annotated_filtered.json")
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)

    print(f"{path.name}: {len(data)} elements, {math.ceil(len(data) / chunk_size)} chunk(s)")

    for i in range(0, len(data), chunk_size):
        chunk_name = f"{base_name}_chunk_{i // chunk_size}.json"
        with open(output_dir / chunk_name, "w", encoding="utf-8") as f:
            json.dump(data[i : i + chunk_size], f, ensure_ascii=False)
EOF

echo ""
echo "Terminé. Chunks prêts pour l'annotation picto dans : $CHUNK_DIR"
