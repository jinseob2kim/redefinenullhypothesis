"""Mark changes between two DOCX files produced by the same Quarto/pandoc pipeline.

Usage: python3 mark_changes.py OLD.docx NEW.docx OUT.docx

The output is NEW.docx with
  - inserted or revised text highlighted in yellow,
  - deleted text re-inserted in red strikethrough at its old position,
  - tables and figures whose content changed highlighted as a whole.
Blocks (paragraphs and tables) are aligned with difflib; matched paragraphs are compared
run by run (pandoc writes one run per word), and display/inline equations are compared as units.
"""
import copy
import difflib
import hashlib
import sys
import zipfile

from lxml import etree

W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
M = "http://schemas.openxmlformats.org/officeDocument/2006/math"
R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
A = "http://schemas.openxmlformats.org/drawingml/2006/main"
NS = {"w": W, "m": M, "r": R, "a": A}


def q(prefix, tag):
    return "{%s}%s" % (NS[prefix], tag)


def read_docx(path):
    z = zipfile.ZipFile(path)
    doc = etree.fromstring(z.read("word/document.xml"))
    rels = etree.fromstring(z.read("word/_rels/document.xml.rels"))
    media = {}
    for rel in rels:
        target = rel.get("Target")
        if target and target.startswith("media/"):
            media[rel.get("Id")] = hashlib.md5(z.read("word/" + target)).hexdigest()[:10]
    return z, doc, media


def run_text(r):
    return "".join(t.text or "" for t in r.iter(q("w", "t")))


def math_text(m):
    return "$" + "".join(t.text or "" for t in m.iter(q("m", "t"))) + "$"


def atoms(p, media):
    """Word-level units of a paragraph: (kind, text, element)."""
    out = []

    def walk(parent):
        for el in parent:
            tag = etree.QName(el).localname
            ns = etree.QName(el).namespace
            if ns == M and tag in ("oMath", "oMathPara"):
                out.append(("math", math_text(el), el))
            elif ns == W and tag == "r":
                drawings = el.findall(".//" + q("a", "blip"))
                if drawings:
                    h = ",".join(media.get(b.get(q("r", "embed")), "?") for b in drawings)
                    out.append(("img", "[img:" + h + "]", el))
                    continue
                t = run_text(el)
                if t.strip():
                    out.append(("run", t.strip(), el))
            elif ns == W and tag in ("hyperlink", "smartTag", "ins", "fldSimple"):
                walk(el)

    walk(p)
    return out


def split_runs(doc):
    """Split every plain text run into one run per word, so that changes are marked word by word."""
    import re
    for r in list(doc.iter(q("w", "r"))):
        kids = [k for k in r if k.tag != q("w", "rPr")]
        if len(kids) != 1 or kids[0].tag != q("w", "t") or not kids[0].text:
            continue
        chunks = re.findall(r"\S+\s*|\s+", kids[0].text)
        if len(chunks) <= 1:
            continue
        rpr = r.find(q("w", "rPr"))
        for chunk in chunks:
            nr = etree.Element(q("w", "r"))
            if rpr is not None:
                nr.append(copy.deepcopy(rpr))
            t = etree.SubElement(nr, q("w", "t"))
            t.text = chunk
            t.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
            r.addprevious(nr)
        r.getparent().remove(r)


def blocks(doc, media):
    body = doc.find(q("w", "body"))
    out = []
    for el in body:
        tag = etree.QName(el).localname
        if tag == "p":
            at = atoms(el, media)
            out.append({"kind": "p", "el": el, "atoms": at, "sig": " ".join(a[1] for a in at)})
        elif tag == "tbl":
            at = []
            for p in el.iter(q("w", "p")):
                at.extend(atoms(p, media))
            out.append({"kind": "tbl", "el": el, "atoms": at, "sig": "[tbl] " + " ".join(a[1] for a in at)})
    return out


def set_rpr(r, highlight=None, color=None, strike=False):
    """Add formatting to a w:r (or m:r) run."""
    if etree.QName(r).namespace == M:
        rpr = r.find(q("w", "rPr"))
        if rpr is None:
            rpr = etree.Element(q("w", "rPr"))
            mrpr = r.find(q("m", "rPr"))
            if mrpr is not None:
                mrpr.addnext(rpr)
            else:
                r.insert(0, rpr)
    else:
        rpr = r.find(q("w", "rPr"))
        if rpr is None:
            rpr = etree.Element(q("w", "rPr"))
            r.insert(0, rpr)
    for tag, val in (("color", color), ("highlight", highlight)):
        if val:
            for old in rpr.findall(q("w", tag)):
                rpr.remove(old)
            e = etree.SubElement(rpr, q("w", tag))
            e.set(q("w", "val"), val)
    if strike and rpr.find(q("w", "strike")) is None:
        etree.SubElement(rpr, q("w", "strike"))
    # keep CT_RPr child order acceptable to Word: rStyle first, then the rest
    rstyle = rpr.find(q("w", "rStyle"))
    if rstyle is not None:
        rpr.remove(rstyle)
        rpr.insert(0, rstyle)


def mark_inserted(el):
    tag = etree.QName(el).localname
    if etree.QName(el).namespace == M:
        for r in el.iter(q("m", "r")):
            set_rpr(r, highlight="yellow")
    elif tag == "r":
        set_rpr(el, highlight="yellow")
    else:
        for r in el.iter(q("w", "r")):
            set_rpr(r, highlight="yellow")
        for r in el.iter(q("m", "r")):
            set_rpr(r, highlight="yellow")


def deleted_element(kind, text, old_el):
    """A red strikethrough copy of a deleted unit."""
    if kind == "math":
        m = copy.deepcopy(old_el)
        if etree.QName(m).localname == "oMathPara":  # inline position: keep the inner oMath
            inner = m.find(q("m", "oMath"))
            m = inner if inner is not None else m
        for r in m.iter(q("m", "r")):
            set_rpr(r, color="FF0000", strike=True)
        return [m]
    if kind == "img":
        text = "[deleted figure]"
    r = etree.Element(q("w", "r"))
    set_rpr(r, color="FF0000", strike=True)
    t = etree.SubElement(r, q("w", "t"))
    t.text = text + " "
    t.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
    return [r]


def deleted_paragraph(block):
    p = etree.Element(q("w", "p"))
    if block["kind"] == "tbl":
        text = "[deleted table or figure] " + block["sig"][6:206] + ("..." if len(block["sig"]) > 206 else "")
        p.extend(deleted_element("run", text, None))
        return p
    ppr = block["el"].find(q("w", "pPr"))
    if ppr is not None:
        p.append(copy.deepcopy(ppr))
    for kind, text, el in block["atoms"]:
        p.extend(deleted_element(kind, text, el))
    return p


def diff_paragraph(old_b, new_b):
    old_at, new_at = old_b["atoms"], new_b["atoms"]
    sm = difflib.SequenceMatcher(None, [a[1] for a in old_at], [a[1] for a in new_at], autojunk=False)
    for tag, i1, i2, j1, j2 in reversed(sm.get_opcodes()):
        if tag == "equal":
            continue
        for j in range(j1, j2):
            mark_inserted(new_at[j][2])
        if tag in ("replace", "delete") and i2 > i1:
            dels = []
            for i in range(i1, i2):
                dels.extend(deleted_element(*old_at[i]))
            if j1 < len(new_at):
                anchor = new_at[j1][2]
                for d in dels:
                    anchor.addprevious(d)
            elif new_at:
                anchor = new_at[-1][2]
                for d in reversed(dels):
                    anchor.addnext(d)
            else:
                new_b["el"].extend(dels)


def ratio(a, b):
    return difflib.SequenceMatcher(None, [x[1] for x in a["atoms"]], [x[1] for x in b["atoms"]], autojunk=False).ratio()


def align_gap(old_gap, new_gap, threshold=0.45):
    """Monotone matching of two short block lists maximizing total similarity."""
    n, m = len(old_gap), len(new_gap)
    sim = [[0.0] * m for _ in range(n)]
    for i in range(n):
        for j in range(m):
            if old_gap[i]["kind"] == new_gap[j]["kind"]:
                s = ratio(old_gap[i], new_gap[j])
                sim[i][j] = s if s >= threshold else 0.0
    best = [[0.0] * (m + 1) for _ in range(n + 1)]
    for i in range(n - 1, -1, -1):
        for j in range(m - 1, -1, -1):
            best[i][j] = max(best[i + 1][j], best[i][j + 1], (sim[i][j] + best[i + 1][j + 1]) if sim[i][j] > 0 else 0.0)
    pairs, i, j = [], 0, 0
    while i < n and j < m:
        if sim[i][j] > 0 and abs(best[i][j] - (sim[i][j] + best[i + 1][j + 1])) < 1e-12:
            pairs.append((i, j))
            i, j = i + 1, j + 1
        elif best[i][j] == best[i + 1][j]:
            i += 1
        else:
            j += 1
    return pairs


def main(old_path, new_path, out_path):
    _, old_doc, old_media = read_docx(old_path)
    z_new, new_doc, new_media = read_docx(new_path)
    split_runs(old_doc)
    split_runs(new_doc)
    old_blocks, new_blocks = blocks(old_doc, old_media), blocks(new_doc, new_media)

    sm = difflib.SequenceMatcher(None, [b["sig"] for b in old_blocks], [b["sig"] for b in new_blocks], autojunk=False)
    match = {}  # new index -> old index
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            match.update({j1 + k: i1 + k for k in range(i2 - i1)})
        else:
            for a, b in align_gap(old_blocks[i1:i2], new_blocks[j1:j2]):
                match[j1 + b] = i1 + a

    n_ins = n_mod = n_del = 0
    for j, nb in enumerate(new_blocks):
        i = match.get(j)
        if i is None:
            mark_inserted(nb["el"])
            n_ins += 1
        elif old_blocks[i]["sig"] != nb["sig"]:
            n_mod += 1
            if nb["kind"] == "p":
                diff_paragraph(old_blocks[i], nb)
            else:
                mark_inserted(nb["el"])

    # Deleted blocks: insert after the new block that follows the previous surviving old block
    old_to_new = {i: j for j, i in match.items()}
    last_new = None
    pending = []
    for i, ob in enumerate(old_blocks):
        if i in old_to_new:
            for d in pending:
                anchor = new_blocks[old_to_new[i]]["el"]
                anchor.addprevious(deleted_paragraph(d))
            pending = []
            last_new = old_to_new[i]
        else:
            pending.append(ob)
            n_del += 1
    for d in pending:
        new_blocks[-1]["el"].addnext(deleted_paragraph(d))

    # Note at the top of the document
    body = new_doc.find(q("w", "body"))
    note = etree.Element(q("w", "p"))
    r = etree.SubElement(note, q("w", "r"))
    set_rpr(r, color="C00000")
    t = etree.SubElement(r, q("w", "t"))
    t.text = ("Revised manuscript with changes marked: new or revised text is highlighted in yellow, and deleted text "
              "is shown in red strikethrough. Tables and figures whose content changed are highlighted as a whole.")
    body.insert(0, note)

    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as out:
        for item in z_new.infolist():
            data = z_new.read(item.filename)
            if item.filename == "word/document.xml":
                data = etree.tostring(new_doc, xml_declaration=True, encoding="UTF-8", standalone=True)
            out.writestr(item, data)
    print(f"blocks old={len(old_blocks)} new={len(new_blocks)}: inserted={n_ins} modified={n_mod} deleted={n_del}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
