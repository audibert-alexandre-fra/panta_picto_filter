import argparse
import json
from pathlib import Path


def extract_questions(input_dir: str, output_path: str, pattern: str) -> None:
    """Gather every question (sentence ending with "?") of the deduplicated corpora.

    Args:
        input_dir: Directory holding the deduplicated ``.json`` corpora.
        output_path: ``.json`` file the questions are written to.
        pattern: Glob selecting the corpora inside ``input_dir``.
    """
    questions: list[dict] = []
    for path in sorted(Path(input_dir).glob(pattern)):
        source = path.name.split("-")[0]
        with open(path, "r", encoding="utf-8") as f:
            data: list[dict] = json.load(f)

        kept = [
            {"source": source, **row}
            for row in data
            if row.get("text_detok", row["text"]).strip().endswith("?")
        ]
        print(f"{path.name}: {len(kept)} / {len(data)} questions ({len(kept) / len(data):.1%})")
        questions.extend(kept)

    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(questions, f, ensure_ascii=False, indent=4)
    print(f"Total: {len(questions)} questions -> {output_path}")


def parse_args() -> argparse.Namespace:
    """Parse command-line arguments.

    Returns:
        Parsed arguments with ``input_dir``, ``output`` and ``pattern``.
    """
    parser = argparse.ArgumentParser(description="Extract all questions from the deduplicated corpora")
    parser.add_argument("--input_dir", type=str, default="outputs")
    parser.add_argument("--output", type=str, default="outputs/questions.json")
    parser.add_argument("--pattern", type=str, default="*_clean_dedup.json")
    return parser.parse_args()


if __name__ == "__main__":
    args = parse_args()
    extract_questions(input_dir=args.input_dir, output_path=args.output, pattern=args.pattern)
