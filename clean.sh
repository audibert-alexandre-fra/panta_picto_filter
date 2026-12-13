#!/bin/bash
# ---------------------------------------------------------------------------
# clean.sh
#
# Nettoyage des *_sentences.json bruts de outputs/, avant la validation LLM :
#   1. pre_clean.py : encodage, étiquettes "Label:", *, phrases tronquées,
#                     doublons exacts, ajout de text_detok -> *_clean.json
#   2. dedup.py     : déduplication sémantique (embeddings + cosinus),
#                     chaque fichier indépendamment       -> *_clean_dedup.json
#
# Chaque étape est sautée si son fichier de sortie existe déjà, donc on peut
# relancer le script après un crash sans tout refaire.
#
# Usage :
#   ./clean.sh [outputs_dir] [threshold] [model]
#
#   $1 : dossier contenant les *.json bruts (par défaut: outputs)
#   $2 : seuil de cosinus pour la déduplication (par défaut: 0.95)
#   $3 : modèle d'embeddings HF
#        (par défaut: sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2)
#
# L'étape 2 utilise le GPU s'il y en a un (sinon CPU, beaucoup plus lent).
# En mode offline, le modèle d'embeddings doit être dans le cache HF.
# ---------------------------------------------------------------------------

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_DIR="$(cd "${1:-$ROOT_DIR/outputs}" && pwd)"
THRESHOLD="${2:-0.95}"
MODEL="${3:-sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2}"

source "$ROOT_DIR/.venv/bin/activate"
# Les scripts utilisent des imports non qualifiés (from utils import ...)
cd "$ROOT_DIR/src/panta_picto_filter"

shopt -s nullglob
raw_files=()
for f in "$INPUT_DIR"/*.json; do
    # On ne garde que les fichiers bruts, pas les sorties des étapes
    [[ "$f" == *_annotated*.json || "$f" == *_clean*.json ]] && continue
    raw_files+=("$f")
done

if [[ ${#raw_files[@]} -eq 0 ]]; then
    echo "Erreur : aucun fichier .json brut dans '$INPUT_DIR'." >&2
    exit 1
fi

for raw in "${raw_files[@]}"; do
    stem="${raw%.json}"
    cleaned="${stem}_clean.json"
    deduped="${stem}_clean_dedup.json"

    echo "=== $(basename "$raw") ==="

    if [[ -f "$cleaned" ]]; then
        echo "[1/2] pre_clean déjà fait : $(basename "$cleaned")"
    else
        echo "[1/2] pre_clean..."
        python3 pre_clean.py "$raw"
    fi

    if [[ -f "$deduped" ]]; then
        echo "[2/2] déduplication déjà faite : $(basename "$deduped")"
    else
        echo "[2/2] déduplication sémantique (seuil $THRESHOLD)..."
        python3 dedup.py "$cleaned" --threshold "$THRESHOLD" --model "$MODEL"
    fi
done

echo ""
echo "Terminé. Fichiers nettoyés et dédupliqués : $INPUT_DIR/*_clean_dedup.json"
