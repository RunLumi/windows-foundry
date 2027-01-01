#!/usr/bin/env python3
"""Write the synthetic OFL-02 test PDFs described in ground_truth.json.

Modes:
  original     the text as written, nothing redacted
  visual_only  a black box over each line that holds an identifier; the text stays
               underneath (the usual failure: it looks redacted and is not)
  reference    the forms FRCP 5.2(a) allows, hidden lines dropped, annotations and
               metadata removed. Used only to self-test check_leftovers.py; it is
               not a candidate output.
Usage: python make_corpus.py <original|visual_only|reference> <out_dir> [ground_truth.json]
Standard library only.
"""
import json
import os
import sys
import zlib


def esc(s):
    return s.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def content_stream(doc, mode, banner):
    ops = ["BT /F2 8 Tf 60 772 Td (%s) Tj ET" % esc(banner)]
    boxes = []
    y = 736
    for line in doc["lines"]:
        text, hidden = line["text"], line.get("hidden", False)
        if mode == "reference":
            if hidden:
                continue
            for full in sorted(doc["partial"], key=len, reverse=True):
                text = text.replace(full, doc["partial"][full])
        elif mode == "visual_only" and any(m in text for m in doc["must_remove"]):
            boxes.append((56, y - 3, 500, 14))
        if hidden:
            ops.append("1 1 1 rg")
        ops.append("BT /F1 11 Tf 60 %d Td (%s) Tj ET" % (y, esc(text)))
        if hidden:
            ops.append("0 0 0 rg")
        y -= 18
    for x, by, w, h in boxes:
        ops.append("0 0 0 rg %d %d %d %d re f" % (x, by, w, h))
    return "\n".join(ops).encode("latin-1")


def build_pdf(doc, mode, banner):
    annots = [] if mode == "reference" else doc["annotations"]
    content = zlib.compress(content_stream(doc, mode, banner))
    annot_nums = [7 + i for i in range(len(annots))]
    info_num = 7 + len(annots)
    objs = {
        1: b"<< /Type /Catalog /Pages 2 0 R >>",
        2: b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        5: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
        6: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
    }
    annot_ref = " /Annots [%s]" % " ".join("%d 0 R" % n for n in annot_nums) if annots else ""
    objs[3] = ("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R "
               "/Resources << /Font << /F1 5 0 R /F2 6 0 R >> >>%s >>" % annot_ref).encode("latin-1")
    objs[4] = b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(content) + content + b"\nendstream"
    for num, a in zip(annot_nums, annots):
        x1, y1, x2, y2 = a["rect"]
        objs[num] = ("<< /Type /Annot /Subtype /Text /Rect [%d %d %d %d] /Contents (%s) "
                     "/Name /Note /Open false >>" % (x1, y1, x2, y2, esc(a["contents"]))).encode("latin-1")
    author = "" if mode == "reference" else doc["author"]
    subject = "" if mode == "reference" else doc["subject"]
    objs[info_num] = ("<< /Title (%s) /Author (%s) /Subject (%s) /Producer (Synthetic corpus generator) >>"
                      % (esc(doc["title"]), esc(author), esc(subject))).encode("latin-1")
    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = {}
    for num in sorted(objs):
        offsets[num] = len(out)
        out += b"%d 0 obj\n" % num + objs[num] + b"\nendobj\n"
    size = info_num + 1
    xref_at = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % size
    for num in range(1, size):
        out += b"%010d 00000 n \n" % offsets[num]
    out += (b"trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n"
            % (size, info_num, xref_at))
    return bytes(out)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("original", "visual_only", "reference"):
        sys.exit(__doc__)
    mode, out_dir = sys.argv[1], sys.argv[2]
    here = os.path.dirname(os.path.abspath(__file__))
    gt_path = sys.argv[3] if len(sys.argv) > 3 else os.path.join(here, "ground_truth.json")
    with open(gt_path, encoding="utf-8") as f:
        gt = json.load(f)
    os.makedirs(out_dir, exist_ok=True)
    for name, doc in sorted(gt["documents"].items()):
        with open(os.path.join(out_dir, name), "wb") as f:
            f.write(build_pdf(doc, mode, gt["banner"]))
        print("wrote %s (%s)" % (name, mode))


if __name__ == "__main__":
    main()
