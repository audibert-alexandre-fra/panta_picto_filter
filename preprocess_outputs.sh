#!/bin/bash
# ---------------------------------------------------------------------------
# preprocess_outputs.sh
#
# Lance tout le preprocessing (avant l'annotation picto) sur les
# *_sentences.json de outputs/ :
#   1. benoit_format_processing.py : validation LLM  -> *_annotated_filtered.json
#   2. classification_group.py     : classes 1-6     -> *_annotated_filtered_class.json
#   3. balance_classes.py          : garde 1-2, équilibre 3-4-5, retire 6,
#                                    découpe en chunks de 40k -> chunks_balanced_345/
#
# Chaque étape est sautée si son fichier de sortie existe déjà, donc on peut
# relancer le script après un crash sans tout refaire.
#
# Usage :
#   ./preprocess_outputs.sh [outputs_dir] [model]
#
#   $1 : dossier contenant les *.json bruts (par défaut: outputs)
#   $2 : modèle HF utilisé comme juge (par défaut: Qwen/Qwen3-32B)
#
# Les étapes 1 et 2 utilisent vLLM : à lancer sur un noeud GPU.
# ---------------------------------------------------------------------------

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_DIR="$(cd "${1:-$ROOT_DIR/outputs}" && pwd)"
MODEL="${2:-Qwen/Qwen3-32B}"
CLASS_DIR="$INPUT_DIR/filtered_class"
CHUNK_DIR="$INPUT_DIR/chunks_balanced_345"

source "$ROOT_DIR/.venv/bin/activate"
# Les scripts utilisent des imports non qualifiés (from utils import ...)
cd "$ROOT_DIR/src/panta_picto_filter"

mkdir -p "$CLASS_DIR"

shopt -s nullglob
raw_files=()
for f in "$INPUT_DIR"/*.json; do
    # On ne garde que les fichiers bruts, pas les sorties des étapes précédentes
    [[ "$f" == *_annotated*.json ]] && continue
    raw_files+=("$f")
done

if [[ ${#raw_files[@]} -eq 0 ]]; then
    echo "Erreur : aucun fichier .json brut dans '$INPUT_DIR'." >&2
    exit 1
fi

for raw in "${raw_files[@]}"; do
    stem="${raw%.json}"
    filtered="${stem}_annotated_filtered.json"
    classified="${stem}_annotated_filtered_class.json"

    echo "=== $(basename "$raw") ==="

    if [[ -f "$filtered" ]]; then
        echo "[1/2] validation déjà faite : $(basename "$filtered")"
    else
        echo "[1/2] validation LLM..."
        python3 benoit_format_processing.py "$raw" --model "$MODEL"
    fi

    if [[ -f "$classified" ]]; then
        echo "[2/2] classification déjà faite : $(basename "$classified")"
    else
        echo "[2/2] classification LLM..."
        python3 classification_group.py "$filtered" --model "$MODEL"
    fi

    ln -sf "$classified" "$CLASS_DIR/$(basename "$classified")"
done

echo "=== Équilibrage des classes + découpage en chunks ==="
python3 balance_classes.py --input_dir "$CLASS_DIR" --output_dir "$CHUNK_DIR"

echo ""
echo "Terminé. Chunks prêts pour l'annotation picto dans : $CHUNK_DIR"
