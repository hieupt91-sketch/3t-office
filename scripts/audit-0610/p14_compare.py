"""P14: so sanh JSON Word COM (p14_word_dump.ps1) cua tep goc va tep luu -> dem loi theo thuoc tinh.
Chay: python p14_compare.py <src-dump-dir> <saved-dump-dir> [--detail]
Khong in noi dung tai lieu: chi chi so doan va gia tri thuoc tinh."""
import difflib
import json
import re
import sys
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

PARA_PROPS = ["st", "fn", "fs", "b", "it", "u", "c", "hl", "al", "lr", "lsp", "sb", "sa", "li", "ri", "fi",
              "lt", "ls", "tb", "pbb", "kwn", "shd"]
FLOAT_TOL = {"lsp": 0.6, "sb": 0.6, "sa": 0.6, "li": 0.6, "ri": 0.6, "fi": 0.6, "fs": 0.01}


def norm(text: str) -> str:
    text = (text or "").replace("ZQ", "")
    text = re.sub(r"[\r\x07\x0b\x0c\x01\x13\x14\x15]", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def load(path: Path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def differs(key, a, b):
    if key == "fn" and isinstance(a, str) and isinstance(b, str):
        # W34a co y bo phan fallback CSS ("Times New Roman;serif" -> "Times New Roman"): khong tinh la loi
        return a.split(";")[0].strip() != b.split(";")[0].strip()
    if key in FLOAT_TOL and isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) > FLOAT_TOL[key]
    return a != b


def compare(src, dst):
    issues = Counter()
    examples = defaultdict(list)

    def hit(key, example):
        issues[key] += 1
        if len(examples[key]) < 3:
            examples[key].append(example)

    if src["pages"] != dst["pages"]:
        hit("pages", f"{src['pages']}->{dst['pages']}")
    # Word an luon bao View.Type=3; doc thang <w:view> trong settings.xml (che do xem khi nguoi dung mo bang Word)
    def view_of(path):
        try:
            with zipfile.ZipFile(path) as archive:
                found = re.search(r'<w:view\b[^>]*w:val="(\w+)"', archive.read("word/settings.xml").decode("utf-8", "replace"))
                return found.group(1) if found else "print"
        except Exception:
            return "?"
    if view_of(src["file"]) != view_of(dst["file"]):
        hit("view_mode", f"{view_of(src['file'])}->{view_of(dst['file'])}")
    ss, ds = src.get("sections") or [], dst.get("sections") or []
    if len(ss) != len(ds):
        hit("section.count", f"{len(ss)}->{len(ds)}")
    for i, (a, b) in enumerate(zip(ss, ds)):
        for k in a:
            if k == "hf":
                continue
            if differs(k if k not in ("mt", "mb", "ml", "mr", "hd", "fd", "pw", "ph") else "li", a[k], b.get(k)):
                hit(f"section.{k}", f"s{i}:{a[k]}->{b.get(k)}")
        ah, bh = a["hf"].split(), b["hf"].split()
        for x, y in zip(ah, bh):
            if x != y:
                hit("header_footer", f"s{i}:{x}->{y}")
    sp, dp = src.get("paras") or [], dst.get("paras") or []
    sk, dk = [norm(p["t"]) for p in sp], [norm(p["t"]) for p in dp]
    matcher = difflib.SequenceMatcher(None, sk, dk, autojunk=False)
    mapping = {}
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal" or (tag == "replace" and i2 - i1 == j2 - j1):
            for i, j in zip(range(i1, i2), range(j1, j2)):
                mapping[i] = j
    lost = [i for i in range(len(sp)) if i not in mapping and sk[i]]
    matched_targets = set(mapping.values())
    added = [j for j in range(len(dp)) if j not in matched_targets and dk[j]]
    lost_empty = sum(1 for i in range(len(sp)) if i not in mapping and not sk[i])
    added_empty = sum(1 for j in range(len(dp)) if j not in matched_targets and not dk[j])
    if lost:
        for i in lost:
            hit("para.lost", f"p{i}")
    if added:
        for j in added:
            hit("para.added", f"p{j}")
    if lost_empty != added_empty:
        hit("para.empty_count", f"lost{lost_empty}/added{added_empty}")
    for i, j in mapping.items():
        a, b = sp[i], dp[j]
        edited = "ZQ" in (b.get("t") or "")
        tag = "E" if edited else "U"
        for k in PARA_PROPS:
            if differs(k, a.get(k), b.get(k)):
                hit(f"para.{k}.{tag}", f"p{i}:{a.get(k)}->{b.get(k)}")
    st, dt = src.get("tables") or [], dst.get("tables") or []
    if len(st) != len(dt):
        hit("table.count", f"{len(st)}->{len(dt)}")
    for ti, (a, b) in enumerate(zip(st, dt)):
        for k in ("rows", "cols", "ncells", "nest", "align", "lind"):
            if differs("li" if k == "lind" else k, a.get(k), b.get(k)):
                hit(f"table.{k}", f"t{ti}:{a.get(k)}->{b.get(k)}")
        ac, bc = (a.get("cells") or "").split(), (b.get("cells") or "").split()
        amap = {c.split(":", 1)[0]: c.split(":")[1:] for c in ac}
        bmap = {c.split(":", 1)[0]: c.split(":")[1:] for c in bc}
        for pos, av in amap.items():
            bv = bmap.get(pos)
            if bv is None:
                hit("table.cell_missing", f"t{ti}:{pos}")
                continue
            if abs(float(av[0]) - float(bv[0])) > 2:
                hit("table.cell_width", f"t{ti}:{pos}:{av[0]}->{bv[0]}")
            if av[1] != bv[1]:
                hit("table.cell_shading", f"t{ti}:{pos}:{av[1]}->{bv[1]}")
            if av[2] != bv[2]:
                hit("table.cell_border", f"t{ti}:{pos}:{av[2]}->{bv[2]}")
            if len(av) > 3 and len(bv) > 3 and av[3] != bv[3]:
                hit("table.cell_valign", f"t{ti}:{pos}:{av[3]}->{bv[3]}")
    ssh, dsh = src.get("shapes") or [], dst.get("shapes") or []
    if len(ssh) != len(dsh):
        hit("shape.count", f"{len(ssh)}->{len(dsh)}")
    for si, (a, b) in enumerate(zip(ssh, dsh)):
        expected_ap = mapping.get(a["ap"] - 1, None)
        if expected_ap is not None and b["ap"] - 1 != expected_ap:
            hit("shape.anchor_para", f"sh{si}:p{a['ap'] - 1}->p{b['ap'] - 1}(exp p{expected_ap})")
        for k in ("type", "wrap", "rh", "rv"):
            if a.get(k) != b.get(k):
                hit(f"shape.{k}", f"sh{si}:{a.get(k)}->{b.get(k)}")
        for k in ("l", "t", "w", "h"):
            if abs((a.get(k) or 0) - (b.get(k) or 0)) > 2:
                hit(f"shape.pos_size", f"sh{si}:{k}:{a.get(k)}->{b.get(k)}")
    si_, di_ = src.get("inline") or [], dst.get("inline") or []
    if len(si_) != len(di_):
        hit("inline.count", f"{len(si_)}->{len(di_)}")
    else:
        for k, (a, b) in enumerate(zip(si_, di_)):
            if a != b:
                hit("inline.size", f"i{k}:{a}->{b}")
    if src.get("tocs") != dst.get("tocs"):
        hit("toc.count", f"{src.get('tocs')}->{dst.get('tocs')}")
    sf, df = src.get("fields") or {}, dst.get("fields") or {}
    for k in set(sf) | set(df):
        if sf.get(k, 0) != df.get(k, 0):
            hit(f"field.type{k}", f"{sf.get(k, 0)}->{df.get(k, 0)}")
    if src.get("footnotes") != dst.get("footnotes"):
        hit("footnote.count", f"{src.get('footnotes')}->{dst.get('footnotes')}")
    return issues, examples, len(mapping), len(sp)


def main():
    src_dir, dst_dir = Path(sys.argv[1]), Path(sys.argv[2])
    detail = "--detail" in sys.argv
    total = Counter()
    files_hit = defaultdict(set)
    all_examples = defaultdict(list)
    for dst_path in sorted(dst_dir.glob("*.json")):
        src_path = src_dir / dst_path.name
        if not src_path.exists():
            continue
        issues, examples, matched, nsrc = compare(load(src_path), load(dst_path))
        name = dst_path.stem
        if detail:
            print(f"== {name} matched {matched}/{nsrc} :: " + ", ".join(f"{k}={v}" for k, v in sorted(issues.items())))
            for k, ex in sorted(examples.items()):
                print(f"   {k}: {'; '.join(ex)}")
        for k, v in issues.items():
            total[k] += v
            files_hit[k].add(name)
            if len(all_examples[k]) < 2:
                all_examples[k].append(f"{name} {examples[k][0]}")
    print("property | cases | files | example")
    for k, v in sorted(total.items(), key=lambda kv: (-len(files_hit[kv[0]]), -kv[1])):
        print(f"{k} | {v} | {len(files_hit[k])} | {' ; '.join(all_examples[k])}")


if __name__ == "__main__":
    main()
