# panta_picto_filter — LLM-as-judge cleaning for FRAAC

This repository contains the **data cleaning and LLM-as-judge filtering
functions** used to build the French text ↔ pictogram corpus of the paper:

> **FRAAC: A French Multimodal Large Language Model and Dataset for
> Pictogram-Based Augmentative and Alternative Communication**
> Alexandre Audibert, François Portet, Benoit Favre, Maja Jonck Hjuler.
> arXiv:2611.20094, 2026.

It takes raw French sentence corpora (Cosmopedia, Gutenberg, Vikidia, WikiHow,
Wikipedia, plus synthetic AAC-style sentences), cleans and deduplicates them,
uses an LLM as a judge to keep only correct French and to assign a complexity
class, and — after the sentences have been translated into pictogram
sequences — uses the LLM judge again to discard pictogram sequences that do
not faithfully convey their source sentence.

All LLM calls use [vLLM](https://github.com/vllm-project/vllm) offline batched
inference (default judge: `Qwen/Qwen3-32B`), so the LLM stages need a GPU.

## Installation

```bash
uv sync                    # Python 3.11
source .venv/bin/activate
```

To pre-download a model into the Hugging Face cache (e.g. before an offline
GPU job): `python3 load_model.py --model "Qwen/Qwen3-32B"`.

## Pipeline

| Step | Script | What it does |
|---|---|---|
| 1. Rule-based cleaning | `pre_clean.py` | Fixes encoding, removes labels/markup, truncated sentences and exact duplicates → `*_clean.json` |
| 2. Semantic deduplication | `dedup.py` | Embedding + cosine-similarity deduplication → `*_clean_dedup.json` |
| 3. LLM judge: text validity | `benoit_format_processing.py` | Keeps only correct, clean French sentences (`valide == 1`) → `*_annotated_filtered.json` |
| 4. LLM judge: complexity | `classification_group.py` | Assigns a complexity class 1–6 (syntax, coreference, named entities; 6 = not French) → `*_annotated_filtered_class.json` |
| 5. Class balancing / chunking | `balance_classes.py`, `processing_before_llm.py`, `split_chunks.py` | Rebalances classes and splits into 40k-row chunks for pictogram annotation |
| *(external)* | — | Sentences are translated into pictogram sequences (`*.parquet` with `text` / `tokens` / `pictos`) |
| 6. LLM judge: text ↔ pictograms | `filtering_picto.py` | Checks that the pictogram sequence still conveys the sentence (simplification accepted; contradiction, off-topic or missing main event rejected) → `*_filtering_text_picto.json` |
| 7. Final filtering | `last_filtering.py` | Keeps accepted pairs, removes repeated consecutive pictograms and duplicate texts → `final_parquet_dataset/*.parquet` |

Prompts for the three judge tasks are in `src/panta_picto_filter/prompt.py`,
the model wrapper in `model.py` (`LlmAsJudge`), and robust JSON parsing of the
judge's answers in `process_output.py`.

### Running

Shell wrappers chain the steps and skip any step whose output already exists:

```bash
./clean.sh [outputs_dir] [threshold] [embedding_model]        # steps 1–2
./preprocess_outputs_validation.sh [outputs_dir] [model]      # step 3 + chunking
./preprocess_outputs.sh [outputs_dir] [model]                 # steps 3–5
```

Scripts using unqualified imports (`from utils import ...`) must be run from
inside `src/panta_picto_filter/`, e.g.:

```bash
cd src/panta_picto_filter
python3 filtering_picto.py my_corpus.parquet --eval   # first 128 rows + reasoning log
python3 filtering_picto.py my_corpus.parquet
```

`launch.slurm` and `build_sh_filtering.sh` are used to run the judge at scale
on a Slurm cluster (one job per parquet file).

### Synthetic AAC sentences

`src/synthetic_generation/` generates French sentences in an AAC register
(needs, emotions, requests, dialogue) with vLLM, from combinatorial seeds
(theme × place × speaker × intention × complexity × tense × sentence type).
The output then goes through the same cleaning chain above.

```bash
cd src/synthetic_generation
python3 generate.py      # → outputs/synthetic-fr_sentences.json
python3 diversity.py ../../outputs/synthetic-fr_sentences.json   # diversity / collapse indicators
```

## Citation

If you use this code, please cite:

```bibtex
@article{audibert2026fraac,
  title={FRAAC: A French Multimodal Large Language Model and Dataset for Pictogram-Based Augmentative and Alternative Communication},
  author={Audibert, Alexandre and Portet, Fran{\c{c}}ois and Favre, Benoit and Hjuler, Maja Jonck},
  journal={arXiv preprint arXiv:2611.20094},
  year={2026}
}
```
