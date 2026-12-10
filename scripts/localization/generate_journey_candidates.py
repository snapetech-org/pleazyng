#!/usr/bin/env python3
"""Batch pinned-model drafts for explicit journeys without editing catalogs.

Candidate generation is not semantic or native-speaker review. Outputs retain
source hashes, failed interpolation flags, and optional back translations so
promotion can be reviewed separately from generation.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import time

from generate_candidates import MODEL, REVISION, PLACEHOLDER, flatten, protect, restore

ROOT = Path(__file__).resolve().parents[2]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model-directory", type=Path, required=True)
    parser.add_argument("--output-directory", type=Path, required=True)
    parser.add_argument("--prefix", action="append", required=True)
    parser.add_argument("--locales", nargs="*")
    parser.add_argument("--back-translate", action="store_true")
    args = parser.parse_args()

    import ctranslate2
    import sentencepiece
    from opencc import OpenCC

    source_bytes = (ROOT / "lib/i18n/en.i18n.json").read_bytes()
    source = flatten(json.loads(source_bytes))
    catalog = json.loads((ROOT / "lib/i18n/locale_catalog.json").read_text())
    locales = args.locales or [code for code in catalog["locales"] if code != "en" and code not in catalog["regionalParents"]]
    if any(code not in catalog["locales"] or code in catalog["regionalParents"] or code == "en" for code in locales):
        parser.error("Choose non-English base locales")
    models = list(args.model_directory.glob("*.model")) + list(args.model_directory.glob("*.spm"))
    if len(models) != 1:
        parser.error("Pinned model directory must contain exactly one SentencePiece model")
    tokenizer = sentencepiece.SentencePieceProcessor(model_file=str(models[0]))
    translator = ctranslate2.Translator(str(args.model_directory), device="cpu", compute_type="int8", inter_threads=2, intra_threads=2)
    args.output_directory.mkdir(parents=True, exist_ok=True)

    def translate(texts: list[str], origin: str, destination: str) -> list[str]:
        tokens = [[f"__{origin}__", *tokenizer.encode(text, out_type=str), "</s>"] for text in texts]
        results = translator.translate_batch(
            tokens, target_prefix=[[f"__{destination}__"] for _ in tokens],
            beam_size=4, repetition_penalty=1.15, no_repeat_ngram_size=3,
            max_decoding_length=512, max_batch_size=24,
        )
        return [tokenizer.decode(row.hypotheses[0][1:] if row.hypotheses[0][:1] == [f"__{destination}__"] else row.hypotheses[0]).strip() for row in results]

    for locale in locales:
        destination = args.output_directory / f"{locale}.json"
        if destination.exists():
            prior = json.loads(destination.read_text())
            if prior.get("sourceSha256") == hashlib.sha256(source_bytes).hexdigest() and prior.get("prefixes") == args.prefix:
                print(f"{locale}: reuse complete candidate checkpoint", flush=True)
                continue
        target = flatten(json.loads((ROOT / f"lib/i18n/{locale}.i18n.json").read_text()))
        pairs = [(key, text) for key, text in source.items() if isinstance(text, str) and any(key.startswith(prefix) for prefix in args.prefix) and not str(target.get(key, "")).strip()]
        language = {"nb": "no", "zh-Hant": "zh"}.get(locale, locale)
        converter = OpenCC("s2twp") if locale == "zh-Hant" else None
        records = {}
        began = time.monotonic()
        for offset in range(0, len(pairs), 24):
            batch = pairs[offset:offset + 24]
            masked = [protect(text) for _, text in batch]
            outputs = translate([text for text, _ in masked], "en", language)
            back = translate(outputs, language, "en") if args.back_translate else [None] * len(outputs)
            for (key, original), (_, variables), translated, reversed_text in zip(batch, masked, outputs, back):
                flags = []
                try:
                    translated = restore(translated, variables)
                except ValueError:
                    flags.append("interpolation-changed")
                if converter:
                    translated = converter.convert(translated)
                if not translated or Counter(PLACEHOLDER.findall(translated)) != Counter(PLACEHOLDER.findall(original)):
                    flags.append("invalid-interpolation-or-empty")
                if translated.casefold() == original.casefold():
                    flags.append("unchanged-source")
                records[key] = {
                    "source": original,
                    "sourceSha256": hashlib.sha256(original.encode()).hexdigest(),
                    "translation": translated,
                    "backTranslation": reversed_text,
                    "flags": flags,
                }
            print(f"{locale}: {min(offset + 24, len(pairs))}/{len(pairs)} candidates ({time.monotonic() - began:.1f}s)", flush=True)
        destination.write_text(json.dumps({
            "schemaVersion": 1, "locale": locale, "model": MODEL, "revision": REVISION,
            "sourceSha256": hashlib.sha256(source_bytes).hexdigest(), "prefixes": args.prefix,
            "nativeSpeakerReviewed": False, "semanticReviewComplete": False,
            "entries": records,
        }, ensure_ascii=False, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
