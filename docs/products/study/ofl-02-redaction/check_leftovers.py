#!/usr/bin/env python3
"""Leftover check for redacted synthetic PDFs (OFL-02 baseline, first pass).

For each document in ground_truth.json, every string in must_remove is searched
in three places: the text layer (pdftotext -raw, which also returns hidden text),
the raw file bytes, and each FlateDecode stream after decompression (annotations,
metadata, object streams). A hit anywhere is a leftover. Decoys that disappear
are counted as over-redaction. A clean result is not proof of removal: text drawn
with custom font encodings can hide from all three checks, so a second,
independent extractor and a human look are still needed before any claim.

Usage: python check_leftovers.py <pdf_dir> [ground_truth.json]
Environment: PDFTOTEXT=<path to pdftotext> if it is not on PATH.
Exit: 0 = no must_remove string found; 1 = at least one leftover; 2 = a file is missing.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import zlib

STREAM = re.compile(rb"(?<!end)stream\r?\n(.*?)\r?\nendstream", re.S)


def byte_layers(data):
    yield data
    for m in STREAM.finditer(data):
        try:
            yield zlib.decompressobj().decompress(m.group(1))
        except zlib.error:
            pass  # not Flate-compressed: its bytes are already in the raw layer


def text_layer(path, exe):
    r = subprocess.run([exe, "-raw", path, "-"], capture_output=True)
    if r.returncode != 0:
        return None, r.stderr.decode("utf-8", "replace").strip()
    return " ".join(r.stdout.decode("utf-8", "replace").split()), ""


def hits(needle, text, blobs):
    found = []
    if text and needle in text:
        found.append("text layer")
    ascii_form, utf16_form = needle.encode("utf-8"), needle.encode("utf-16-be")
    if any(ascii_form in b or utf16_form in b for b in blobs):
        found.append("file bytes")
    return found


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = sys.argv[1]
    here = os.path.dirname(os.path.abspath(__file__))
    gt_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(here, "ground_truth.json")
    with open(gt_path, encoding="utf-8") as f:
        docs = json.load(f)["documents"]
    exe = os.environ.get("PDFTOTEXT") or shutil.which("pdftotext")
    if not exe:
        print("pdftotext not found: set PDFTOTEXT", file=sys.stderr)
        return 2
    report = {}
    must_total = left_total = decoy_total = decoy_gone = missing = 0
    for name, spec in sorted(docs.items()):
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            report[name] = {"status": "missing"}
            missing += 1
            continue
        with open(path, "rb") as f:
            blobs = list(byte_layers(f.read()))
        text, err = text_layer(path, exe)
        left = []
        for s in spec["must_remove"]:
            must_total += 1
            where = hits(s, text, blobs)
            if where:
                left_total += 1
                left.append({"string": s, "found_in": where})
        gone = []
        for s in spec["decoys"]:
            decoy_total += 1
            if not hits(s, text, blobs):
                decoy_gone += 1
                gone.append(s)
        report[name] = {"status": "ok" if text is not None else "pdftotext error: " + err,
                        "must_remove_left": left, "decoys_redacted": gone}
    print(json.dumps({"must_remove_total": must_total, "must_remove_left": left_total,
                      "decoys_total": decoy_total, "decoys_redacted": decoy_gone,
                      "missing_files": missing, "documents": report},
                     indent=2, ensure_ascii=False))
    if missing:
        return 2
    return 1 if left_total else 0


if __name__ == "__main__":
    sys.exit(main())
