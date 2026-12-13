#!/bin/bash
# ---------------------------------------------------------------------------
# generate_slurm_jobs.sh
#
# Génère un fichier .slurm par fichier .parquet trouvé dans PARQUET_DIR,
# à partir d'un template .slurm existant.
#
# Usage :
#   ./generate_slurm_jobs.sh template.slurm [picto_without_process] [slurm_jobs]
#
#   $1 : chemin vers le fichier .slurm template (obligatoire)
#   $2 : dossier contenant les .parquet (par défaut: picto_without_process)
#   $3 : dossier de sortie pour les .slurm générés (par défaut: slurm_jobs)
# ---------------------------------------------------------------------------

set -euo pipefail

TEMPLATE="${1:?Usage: $0 template.slurm [parquet_dir] [output_dir]}"
PARQUET_DIR="${2:-picto_without_process}"
OUTPUT_DIR="${3:-slurm_jobs}"

if [[ ! -f "$TEMPLATE" ]]; then
    echo "Erreur : le template '$TEMPLATE' n'existe pas." >&2
    exit 1
fi

if [[ ! -d "$PARQUET_DIR" ]]; then
    echo "Erreur : le dossier '$PARQUET_DIR' n'existe pas." >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
mkdir -p "./logs_slurm"

# Chemin absolu du dossier parquet, pour que srun fonctionne peu importe
# depuis où le job est soumis.
PARQUET_DIR_ABS="$(cd "$PARQUET_DIR" && pwd)"

count=0

for parquet_file in "$PARQUET_DIR"/*.parquet; do
    [[ -e "$parquet_file" ]] || { echo "Aucun fichier .parquet trouvé dans '$PARQUET_DIR'."; exit 1; }

    base_name="$(basename "$parquet_file" .parquet)"
    new_slurm="$OUTPUT_DIR/${base_name}.slurm"
    full_parquet_path="$PARQUET_DIR_ABS/${base_name}.parquet"

    # On repart à chaque fois du template original
    cp "$TEMPLATE" "$new_slurm"

    # --job-name
    sed -i "s|^#SBATCH --job-name=.*|#SBATCH --job-name=${base_name}_eval|" "$new_slurm"

    # --output / --error
    sed -i "s|^#SBATCH --output=.*|#SBATCH --output=./logs_slurm/${base_name}_eval.out|" "$new_slurm"
    sed -i "s|^#SBATCH --error=.*|#SBATCH --error=./logs_slurm/${base_name}_eval.err|" "$new_slurm"

    # Ligne srun : on remplace l'ancien fichier .parquet (dernier argument)
    # par le chemin complet du nouveau fichier .parquet
    sed -i -E "s|(srun .*filtering_picto\.py )\S+\.parquet|\1${full_parquet_path}|" "$new_slurm"

    echo "Créé : $new_slurm  (parquet: $full_parquet_path)"
    count=$((count + 1))
done

echo ""
echo "Terminé : $count fichier(s) .slurm généré(s) dans '$OUTPUT_DIR'."
echo "Pour tout soumettre : for f in $OUTPUT_DIR/*.slurm; do sbatch \"\$f\"; done"