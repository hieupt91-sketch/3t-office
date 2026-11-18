#!/usr/bin/env python3
"""G2 giai doan 1 — Cong kiem tep OOXML ghi ra (khong dependency moi).

Kiem tra mot goi OOXML (.docx/.xlsx/.pptx va cac bien the mau nhu
.dotx/.xlsm/.potx) o muc cau truc goi, truoc khi mo bang Word/Excel/
PowerPoint hay LibreOffice:

  * ZIP doc duoc, khong trung/ban muc, khong hong CRC;
  * ``[Content_Types].xml`` phu moi part, khong tro den part khong ton tai;
  * moi relationship tro dung, khong trung Id, khong treo;
  * moi part XML deu well-formed;
  * ``wp:docPr/@id`` khong trung; ``cNvPr/@id`` khong trung trong cung part;
  * cac id tham chieu ton tai: r:id (relationship), numId/abstractNumId,
    styleId, footnote/endnote id, comment id, sheet id/name, chi so
    sharedStrings, chi so style (cellXfs), numFmtId tu dinh nghia.

Cach dung::

    python3 scripts/ooxml-check/check_package.py <tep...> [--json]
    python3 scripts/ooxml-check/check_package.py <tep...> --baseline baseline.json

Ma thoat: 0 = khong co loi MOI; 1 = co loi moi; 2 = loi su dung (khong co
tep, duong dan khong ton tai). Loi da ghi trong baseline (``--baseline``)
duoc bao la KNOWN va khong lam hong cong — chi cam loi moi.

Phieu: #58; dac ta: ``docs/sync/DIRECTIVE-MUSE-LOP-RIENG-0511.md`` muc G2.
Giai doan 2 (kiem theo XSD ECMA-376 + lxml) la viec rieng, chua co o day.
Chi dung thu vien chuan Python.
"""

from __future__ import annotations

import argparse
import json
import posixpath
import sys
import zipfile
import zlib
from collections import Counter
from pathlib import Path
from urllib.parse import unquote
from xml.etree import ElementTree as ET

NS_R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
NS_W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
NS_WP = "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"

OFFICE_DOCUMENT_TYPE_SUFFIX = "/officeDocument"
BUILTIN_NUMFMT_MAX = 163


def _local(tag: str) -> str:
    """Ten cuc bo cua mot the XML (bo namespace)."""
    return tag.rsplit("}", 1)[-1] if "}" in tag else tag


def _ns(tag: str) -> str:
    return tag[1:].split("}", 1)[0] if tag.startswith("{") else ""


def _int_or_none(text) -> int | None:
    if text is None:
        return None
    try:
        return int(str(text).strip())
    except (TypeError, ValueError):
        return None


class Finding:
    """Mot loi cau truc tim thay trong goi."""

    def __init__(self, code: str, part: str, detail: str) -> None:
        self.code = code
        self.part = part
        self.detail = detail

    def as_dict(self) -> dict:
        return {"code": self.code, "part": self.part, "detail": self.detail}


class PackageCheck:
    """Kiem tra mot tep OOXML."""

    def __init__(self, path: Path) -> None:
        self.path = path
        self.findings: list[Finding] = []
        self.names: list[str] = []          # ten part trong ZIP (khong ke thu muc)
        self._zip: zipfile.ZipFile | None = None
        self._xml_cache: dict[str, ET.Element | None] = {}
        self._xml_error: dict[str, str] = {}
        self._bad_entries: set[str] = set()
        self._zip_ok = False

    # -- tien ich ----------------------------------------------------

    def _err(self, code: str, part: str, detail: str) -> None:
        self.findings.append(Finding(code, part, detail))

    def _read(self, name: str) -> bytes | None:
        """Doc mot part; None neu khong doc duoc (loi da ghi).

        Part da biet hong (da ghi ``zip-bad-entry``) thi tra None im lang
        — khong bao trung thanh ``zip-truncated``.
        """
        assert self._zip is not None
        if name in self._bad_entries:
            return None
        try:
            return self._zip.read(name)
        except (KeyError, zipfile.BadZipFile, EOFError, OSError) as exc:
            self._err("zip-truncated", name, f"khong doc duoc part: {exc}")
            return None

    def _xml(self, name: str) -> ET.Element | None:
        """Parse mot part XML; None neu hong (loi luu trong _xml_error).

        Ham nay KHONG tu ghi finding: ben goi se ghi ma phu hop
        (``xml-malformed`` chung, hoac ``content-types-not-xml`` /
        ``rels-not-xml`` chuyen biet) de tranh bao trung mot loi.
        Ket qua duoc cache de cac buoc kiem sau dung lai.
        """
        if name in self._xml_cache:
            return self._xml_cache[name]
        raw = self._read(name)
        if raw is None:
            self._xml_cache[name] = None
            return None
        try:
            root = ET.fromstring(raw)
        except ET.ParseError as exc:
            self._xml_error[name] = str(exc)
            self._xml_cache[name] = None
            return None
        self._xml_cache[name] = root
        return root

    @staticmethod
    def _rels_name_for(part: str) -> str | None:
        """Ten tep .rels cua mot part, hoac None neu part khong co rels."""
        if part in ("[Content_Types].xml", "_rels/.rels"):
            return None
        if "/" in part:
            folder, base = part.rsplit("/", 1)
            return f"{folder}/_rels/{base}.rels"
        return f"_rels/{part}.rels"

    @staticmethod
    def _owner_of_rels(rels_name: str) -> str:
        """Part ma mot tep .rels thuoc ve ('' = goc cua goi)."""
        if rels_name == "_rels/.rels":
            return ""
        folder, base = rels_name.rsplit("/", 1)
        owner_folder = folder[: -len("/_rels")] if folder.endswith("/_rels") else folder
        owner_base = base[: -len(".rels")]
        return f"{owner_folder}/{owner_base}" if owner_folder else owner_base

    @staticmethod
    def _resolve(source_part: str, target: str) -> str:
        """Giai Target tuong doi ve ten part chuan (bo '/', chuan hoa).

        Target trong .rels luon tuong doi theo PART CHU (part ma .rels
        thuoc ve), khong phai theo vi tri tep .rels.
        """
        target = unquote(target.strip())
        if target.startswith("/"):
            joined = target[1:]
        else:
            base = source_part.rsplit("/", 1)[0] if "/" in source_part else ""
            joined = posixpath.join(base, target) if base else target
        return posixpath.normpath(joined)

    def _rels_map(self, part: str) -> dict[str, dict] | None:
        """Bang relationship cua mot part: {Id: {type, target, mode}}.

        None neu khong co tep .rels HOAC tep .rels hong (loi da ghi rieng
        bang ma ``rels-not-xml``); ben goi phan biet hai truong hop nay
        qua ``self._rels_name_for(part) in self.names``.
        """
        rels_name = self._rels_name_for(part)
        if rels_name is None or rels_name not in self.names:
            return None
        root = self._xml(rels_name)
        if root is None:
            return None
        out: dict[str, dict] = {}
        for rel in root:
            if _local(rel.tag) != "Relationship":
                continue
            rid = rel.get("Id")
            if rid is not None:
                out[rid] = {
                    "type": rel.get("Type", ""),
                    "target": rel.get("Target", ""),
                    "mode": rel.get("TargetMode", ""),
                }
        return out

    def _find_bad_entry(self) -> str | None:
        """Ten part dau tien doc hong (CRC sai / du lieu nen hong).

        Khong dung ``ZipFile.testzip()`` truc tiep: dong nen hong co the
        lam no nem ``zlib.error`` thay vi ``BadZipFile``. Doc tung part
        mot va bat moi loi giai nen.
        """
        assert self._zip is not None
        for info in self._zip.infolist():
            if info.filename.endswith("/"):
                continue
            try:
                with self._zip.open(info.filename) as fh:
                    while fh.read(1 << 20):
                        pass
            except (zipfile.BadZipFile, zlib.error, EOFError,
                    RuntimeError, OSError):
                return info.filename
        return None

    # -- chay kiem tra ------------------------------------------------

    def run(self) -> list[Finding]:
        if not self._open_zip():
            return self.findings
        self._check_content_types()
        self._check_relationships()
        self._check_xml_wellformed()
        self._check_relationship_ids()
        self._check_shape_ids()
        self._check_docx()
        self._check_xlsx()
        self._check_pptx()
        return self.findings

    def _open_zip(self) -> bool:
        raw_head = b""
        try:
            with open(self.path, "rb") as fh:
                raw_head = fh.read(4)
        except OSError as exc:
            self._err("not-a-zip", "", f"khong mo duoc tep: {exc}")
            return False
        if not zipfile.is_zipfile(self.path):
            if raw_head[:4] == b"PK\x03\x04":
                self._err("zip-truncated", "",
                          "tep bat dau bang PK nhung thieu End of Central "
                          "Directory (bi cat giua chung)")
            else:
                self._err("not-a-zip", "", "tep khong phai la ZIP")
            return False
        try:
            self._zip = zipfile.ZipFile(self.path)
        except zipfile.BadZipFile as exc:
            self._err("zip-truncated", "", f"khong mo duoc ZIP: {exc}")
            return False
        self.names = [n for n in self._zip.namelist() if not n.endswith("/")]
        bad = self._find_bad_entry()
        if bad is not None:
            self._bad_entries.add(bad)
            self._err("zip-bad-entry", bad,
                      "CRC khong khop hoac du lieu nen bi hong")
        counts = Counter(self.names)
        for name, count in counts.items():
            if count > 1:
                self._err("zip-duplicate-part", name,
                          f"ten part xuat hien {count} lan trong ZIP")
        # Bo trung ten truoc khi kiem tiep: neu khong, cac buoc sau se
        # duyet cung mot part 2 lan va bao trung gia (vi du docPr).
        self.names = list(dict.fromkeys(self.names))
        lowered: dict[str, str] = {}
        for name in self.names:
            key = name.lower()
            if key in lowered and lowered[key] != name:
                self._err("zip-part-case-collision", name,
                          f"trung ten part chi khac hoa/thuong voi "
                          f"'{lowered[key]}' (ten part so sanh khong phan "
                          f"biet hoa/thuong)")
            lowered.setdefault(key, name)
        self._zip_ok = True
        return True

    def _check_content_types(self) -> None:
        name = "[Content_Types].xml"
        if name not in self.names:
            self._err("missing-content-types", name,
                      "thieu [Content_Types].xml")
            return
        root = self._xml(name)
        if root is None:
            if name in self._bad_entries:
                return  # loi zip-bad-entry da ghi, khong bao them
            self._err("content-types-not-xml", name,
                      f"[Content_Types].xml khong phai XML hop le: "
                      f"{self._xml_error.get(name, '')}")
            return
        defaults: dict[str, str] = {}
        overrides: dict[str, str] = {}
        for child in root:
            kind = _local(child.tag)
            if kind == "Default":
                ext = child.get("Extension")
                ctype = child.get("ContentType")
                if ext is None or ctype is None:
                    self._err("content-types-bad-entry", name,
                              "Default thieu Extension hoac ContentType")
                    continue
                if ext in defaults:
                    self._err("content-types-duplicate-default", name,
                              f"Default cho Extension '{ext}' lap lai")
                defaults[ext] = ctype
            elif kind == "Override":
                part = child.get("PartName")
                ctype = child.get("ContentType")
                if part is None or ctype is None:
                    self._err("content-types-bad-entry", name,
                              "Override thieu PartName hoac ContentType")
                    continue
                key = part[1:] if part.startswith("/") else part
                if key in overrides:
                    self._err("content-types-duplicate-override", name,
                              f"Override cho part '{key}' lap lai")
                overrides[key] = ctype
        for part in self.names:
            if part == name:
                continue
            if part in overrides:
                continue
            ext = part.rsplit(".", 1)[-1] if "." in part.rsplit("/", 1)[-1] else ""
            if ext and ext in defaults:
                continue
            self._err("content-types-uncovered-part", part,
                      "part khong co Override va khong co Default cho "
                      f"duoi '{ext}' trong [Content_Types].xml")
        for part in overrides:
            if part not in self.names:
                self._err("content-types-dangling-override", part,
                          "Override tro den part khong co trong ZIP")

    def _check_relationships(self) -> None:
        rels_files = [n for n in self.names if n.endswith(".rels")]
        if "_rels/.rels" not in self.names:
            self._err("missing-package-rels", "_rels/.rels",
                      "thieu tep relationship goc _rels/.rels")
        else:
            root = self._xml("_rels/.rels")
            if root is not None:
                has_doc = False
                for rel in root:
                    if _local(rel.tag) != "Relationship":
                        continue
                    if (rel.get("Type", "").endswith(OFFICE_DOCUMENT_TYPE_SUFFIX)
                            and rel.get("Target")):
                        has_doc = True
                if not has_doc:
                    self._err("missing-document-rel", "_rels/.rels",
                              "_rels/.rels khong co relationship toi part "
                              "tai lieu chinh (officeDocument)")
        for rels_name in rels_files:
            owner = self._owner_of_rels(rels_name)
            if rels_name != "_rels/.rels" and owner not in self.names:
                self._err("rels-for-missing-part", rels_name,
                          f"tep rels cua part '{owner}' khong ton tai")
            root = self._xml(rels_name)
            if root is None:
                if rels_name not in self._bad_entries:
                    self._err("rels-not-xml", rels_name,
                              f"tep relationship khong phai XML hop le: "
                              f"{self._xml_error.get(rels_name, '')}")
                continue
            seen: set[str] = set()
            for rel in root:
                if _local(rel.tag) != "Relationship":
                    continue
                rid = rel.get("Id")
                rtype = rel.get("Type")
                target = rel.get("Target")
                mode = rel.get("TargetMode", "")
                if rid is None:
                    self._err("rels-missing-id", rels_name,
                              "Relationship thieu Id")
                    continue
                if rid in seen:
                    self._err("rels-duplicate-id", rels_name,
                              f"Id '{rid}' lap lai trong cung tep rels")
                seen.add(rid)
                if rtype is None:
                    self._err("rels-missing-type", rels_name,
                              f"Relationship Id '{rid}' thieu Type")
                if target is None:
                    self._err("rels-missing-target", rels_name,
                              f"Relationship Id '{rid}' thieu Target")
                    continue
                if mode == "External":
                    continue
                if "://" in target or target.startswith(("mailto:", "file:")):
                    self._err("rels-external-no-mode", rels_name,
                              f"Target tuyet doi '{target}' (Id '{rid}') "
                              f"nhung thieu TargetMode='External'")
                    continue
                resolved = self._resolve(owner, target)
                if resolved not in self.names:
                    self._err("rels-dangling-target", rels_name,
                              f"Target '{target}' (Id '{rid}') giai thanh "
                              f"'{resolved}' khong co trong ZIP")

    def _check_xml_wellformed(self) -> None:
        # [Content_Types].xml va *.rels co ma rieng (content-types-not-xml /
        # rels-not-xml) nen khong bao trung o day.
        for name in self.names:
            if name.endswith((".xml", ".rels")):
                if name == "[Content_Types].xml" or name.endswith(".rels"):
                    continue
                if name in self._bad_entries:
                    continue  # loi zip-bad-entry da ghi
                if self._xml(name) is None:
                    self._err("xml-malformed", name,
                              f"XML khong well-formed: "
                              f"{self._xml_error.get(name, '')}")

    def _check_relationship_ids(self) -> None:
        """Moi thuoc tinh r:* trong cac part XML phai co trong .rels cua part do."""
        for name in self.names:
            if not name.endswith(".xml") or name == "[Content_Types].xml":
                continue
            root = self._xml(name)
            if root is None:
                continue
            refs: list[tuple[str, str]] = []
            for elem in root.iter():
                for attr, value in elem.attrib.items():
                    if _ns(attr) == NS_R and value != "":
                        # Gia tri rong (vi du <a:hlinkClick r:id=""/>) khong
                        # phai la mot tham chieu: cac ung dung bo qua no,
                        # va tep mau cua repo co san truong hop nay.
                        refs.append((_local(attr), value))
            if not refs:
                continue
            rels = self._rels_map(name)
            if rels is None:
                # Chi bao khi tep .rels THAT SU khong co; neu .rels co
                # nhung hong thi loi rels-not-xml da ghi, khong bao them.
                if self._rels_name_for(name) not in self.names:
                    self._err("missing-rels", name,
                              f"part dung {len(refs)} thuoc tinh "
                              f"relationship nhung khong co tep "
                              f"{self._rels_name_for(name)}")
                continue
            for attr, rid in refs:
                if rid not in rels:
                    self._err("dangling-rel-id", name,
                              f"thuoc tinh r:{attr}='{rid}' khong co trong "
                              f"{self._rels_name_for(name)}")

    def _check_shape_ids(self) -> None:
        docpr_seen: dict[str, list[str]] = {}
        for name in self.names:
            if not name.endswith(".xml"):
                continue
            root = self._xml(name)
            if root is None:
                continue
            cnvpr_seen: dict[str, str] = {}
            for elem in root.iter():
                local = _local(elem.tag)
                if local == "docPr" and _ns(elem.tag) == NS_WP:
                    ident = elem.get("id")
                    if ident is None:
                        self._err("docpr-missing-id", name,
                                  "wp:docPr thieu thuoc tinh id")
                        continue
                    num = _int_or_none(ident)
                    if num is None or num <= 0:
                        self._err("docpr-bad-id", name,
                                  f"wp:docPr id='{ident}' khong phai so "
                                  f"nguyen duong")
                        continue
                    docpr_seen.setdefault(ident, []).append(name)
                elif local == "cNvPr":
                    # Khong ap cho DiagramML (namespace dsp,
                    # ppt/diagrams/*.xml): PowerPoint tu viet id="0" cho
                    # moi hinh trong so do SmartArt — dinh danh that nam
                    # o data model, khong phai o day (chung cu: tep mau
                    # that sample-slides-smartart.pptx co 6x id="0").
                    if _ns(elem.tag).endswith("/diagram"):
                        continue
                    ident = elem.get("id")
                    if ident is None:
                        continue
                    if ident in cnvpr_seen:
                        self._err("cnvpr-duplicate-id", name,
                                  f"cNvPr id='{ident}' trung trong cung part")
                    else:
                        cnvpr_seen[ident] = name
        for ident, parts in docpr_seen.items():
            if len(parts) > 1:
                self._err("docpr-duplicate-id", parts[0],
                          f"wp:docPr id='{ident}' xuat hien o {len(parts)} "
                          f"part: {', '.join(sorted(set(parts)))}")

    # -- DOCX ----------------------------------------------------------

    def _word_part(self, suffix: str) -> str | None:
        name = f"word/{suffix}"
        return name if name in self.names else None

    def _check_docx(self) -> None:
        if self._word_part("document.xml") is None:
            return
        numbering = self._word_part("numbering.xml")
        abstract_ids: set[str] = set()
        num_ids: set[str] = set()
        if numbering is not None:
            root = self._xml(numbering)
            if root is not None:
                for elem in root.iter():
                    if _local(elem.tag) == "abstractNum":
                        ident = elem.get(f"{{{NS_W}}}abstractNumId")
                        if ident is not None:
                            abstract_ids.add(ident)
                    elif _local(elem.tag) == "num":
                        ident = elem.get(f"{{{NS_W}}}numId")
                        if ident is not None:
                            num_ids.add(ident)
                for elem in root.iter():
                    if _local(elem.tag) == "abstractNumId":
                        val = elem.get(f"{{{NS_W}}}val")
                        if val is not None and val not in abstract_ids:
                            self._err("dangling-abstract-num-id", numbering,
                                      f"num tro abstractNumId='{val}' khong "
                                      f"ton tai")
        styles = self._word_part("styles.xml")
        style_ids: set[str] = set()
        if styles is not None:
            root = self._xml(styles)
            if root is not None:
                for elem in root.iter():
                    if _local(elem.tag) == "style":
                        ident = elem.get(f"{{{NS_W}}}styleId")
                        if ident is None:
                            continue
                        if ident in style_ids:
                            self._err("duplicate-style-id", styles,
                                      f"styleId '{ident}' dinh nghia 2 lan")
                        style_ids.add(ident)
        footnotes = self._word_part("footnotes.xml")
        footnote_ids: set[str] = set()
        if footnotes is not None:
            root = self._xml(footnotes)
            if root is not None:
                for elem in root.iter():
                    if _local(elem.tag) == "footnote":
                        ident = elem.get(f"{{{NS_W}}}id")
                        if ident is not None:
                            footnote_ids.add(ident)
        endnotes = self._word_part("endnotes.xml")
        endnote_ids: set[str] = set()
        if endnotes is not None:
            root = self._xml(endnotes)
            if root is not None:
                for elem in root.iter():
                    if _local(elem.tag) == "endnote":
                        ident = elem.get(f"{{{NS_W}}}id")
                        if ident is not None:
                            endnote_ids.add(ident)
        comments = self._word_part("comments.xml")
        comment_ids: set[str] = set()
        if comments is not None:
            root = self._xml(comments)
            if root is not None:
                for elem in root.iter():
                    if _local(elem.tag) == "comment":
                        ident = elem.get(f"{{{NS_W}}}id")
                        if ident is not None:
                            comment_ids.add(ident)
        for name in self.names:
            if not (name.startswith("word/") and name.endswith(".xml")):
                continue
            root = self._xml(name)
            if root is None:
                continue
            for elem in root.iter():
                local = _local(elem.tag)
                if local == "numId":
                    val = elem.get(f"{{{NS_W}}}val")
                    if val is not None and val not in num_ids:
                        self._err("dangling-num-id", name,
                                  f"numId='{val}' khong ton tai trong "
                                  f"numbering.xml")
                elif local in ("pStyle", "rStyle", "tblStyle", "numStyle"):
                    val = elem.get(f"{{{NS_W}}}val")
                    if val is not None and val not in style_ids:
                        self._err("dangling-style-id", name,
                                  f"{local}='{val}' khong ton tai trong "
                                  f"styles.xml")
                elif local in ("basedOn", "next", "link"):
                    val = elem.get(f"{{{NS_W}}}val")
                    if val is not None and val not in style_ids:
                        self._err("dangling-style-id", name,
                                  f"{local} tro style '{val}' khong ton tai")
                elif local == "footnoteReference":
                    val = elem.get(f"{{{NS_W}}}id")
                    if val is not None and val not in footnote_ids:
                        self._err("dangling-footnote-id", name,
                                  f"footnoteReference id='{val}' khong ton "
                                  f"tai trong footnotes.xml")
                elif local == "endnoteReference":
                    val = elem.get(f"{{{NS_W}}}id")
                    if val is not None and val not in endnote_ids:
                        self._err("dangling-endnote-id", name,
                                  f"endnoteReference id='{val}' khong ton "
                                  f"tai trong endnotes.xml")
                elif local in ("commentReference", "commentRangeStart",
                               "commentRangeEnd"):
                    val = elem.get(f"{{{NS_W}}}id")
                    if val is not None and val not in comment_ids:
                        self._err("dangling-comment-id", name,
                                  f"{local} id='{val}' khong ton tai trong "
                                  f"comments.xml")

    # -- XLSX ----------------------------------------------------------

    def _check_xlsx(self) -> None:
        if "xl/workbook.xml" not in self.names:
            return
        root = self._xml("xl/workbook.xml")
        if root is not None:
            sheet_ids: set[str] = set()
            sheet_names: set[str] = set()
            for elem in root.iter():
                if _local(elem.tag) != "sheet":
                    continue
                sid = elem.get("sheetId")
                if sid is not None:
                    if sid in sheet_ids:
                        self._err("duplicate-sheet-id", "xl/workbook.xml",
                                  f"sheetId='{sid}' lap lai")
                    sheet_ids.add(sid)
                sname = elem.get("name")
                if sname is not None:
                    key = sname.lower()
                    if key in sheet_names:
                        self._err("duplicate-sheet-name", "xl/workbook.xml",
                                  f"ten sheet '{sname}' lap lai (khong phan "
                                  f"biet hoa/thuong)")
                    sheet_names.add(key)
        shared_count = 0
        if "xl/sharedStrings.xml" in self.names:
            sroot = self._xml("xl/sharedStrings.xml")
            if sroot is not None:
                shared_count = sum(
                    1 for e in sroot.iter() if _local(e.tag) == "si")
        xf_count = 0
        numfmt_ids: set[int] = set()
        if "xl/styles.xml" in self.names:
            stroot = self._xml("xl/styles.xml")
            if stroot is not None:
                for elem in stroot.iter():
                    if _local(elem.tag) == "numFmt":
                        num = _int_or_none(elem.get("numFmtId"))
                        if num is not None:
                            numfmt_ids.add(num)
                cellxfs = None
                for elem in stroot.iter():
                    if _local(elem.tag) == "cellXfs":
                        cellxfs = elem
                        break
                if cellxfs is not None:
                    for child in cellxfs:
                        if _local(child.tag) == "xf":
                            xf_count += 1
                            num = _int_or_none(child.get("numFmtId"))
                            if num is not None and num > BUILTIN_NUMFMT_MAX \
                                    and num not in numfmt_ids:
                                self._err("dangling-numfmt-id", "xl/styles.xml",
                                          f"xf numFmtId='{num}' khong co "
                                          f"trong numFmts (chi co san "
                                          f"0-{BUILTIN_NUMFMT_MAX})")
        for name in self.names:
            if not (name.startswith("xl/worksheets/") and name.endswith(".xml")):
                continue
            sroot = self._xml(name)
            if sroot is None:
                continue
            for elem in sroot.iter():
                if _local(elem.tag) != "c":
                    continue
                cell_type = elem.get("t")
                style_idx = elem.get("s")
                if style_idx is not None:
                    num = _int_or_none(style_idx)
                    if num is None or num < 0 or num >= xf_count:
                        self._err("cell-style-index-out-of-range", name,
                                  f"o {elem.get('r', '?')} style s="
                                  f"'{style_idx}' vuot cellXfs "
                                  f"(co {xf_count} xf)")
                if cell_type == "s":
                    value = None
                    for child in elem:
                        if _local(child.tag) == "v":
                            value = child.text
                            break
                    num = _int_or_none(value)
                    if num is None or num < 0 or num >= shared_count:
                        self._err("shared-string-index-out-of-range", name,
                                  f"o {elem.get('r', '?')} t='s' v='{value}' "
                                  f"vuot sharedStrings (co {shared_count} "
                                  f"chuoi)")

    # -- PPTX ----------------------------------------------------------

    def _check_pptx(self) -> None:
        if "ppt/presentation.xml" not in self.names:
            return
        root = self._xml("ppt/presentation.xml")
        if root is None:
            return
        slide_ids: set[str] = set()
        for elem in root.iter():
            if _local(elem.tag) != "sldId":
                continue
            ident = elem.get("id")
            if ident is None:
                continue
            if ident in slide_ids:
                self._err("duplicate-slide-id", "ppt/presentation.xml",
                          f"sldId id='{ident}' lap lai")
            slide_ids.add(ident)


def load_baseline(path: Path) -> dict[str, list[str]]:
    """Doc baseline: {basename_tep: [ma_loi_da_biet]}."""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"check_package: khong doc duoc baseline {path}: {exc}",
              file=sys.stderr)
        return {}
    if not isinstance(data, dict):
        return {}
    out: dict[str, list[str]] = {}
    for key, value in data.items():
        if isinstance(value, list):
            out[str(key)] = [str(v) for v in value]
    return out


def check_paths(paths: list[Path],
                baseline: dict[str, list[str]]) -> list[dict]:
    """Kiem tra cac tep; tra ve ket qua tung tep (da tach loi moi / da biet)."""
    results = []
    for path in paths:
        checker = PackageCheck(path)
        findings = checker.run()
        known_codes = set(baseline.get(path.name, []))
        new = [f for f in findings if f.code not in known_codes]
        known = [f for f in findings if f.code in known_codes]
        results.append({
            "path": str(path),
            "ok": not new,
            "errors": [f.as_dict() for f in new],
            "known": [f.as_dict() for f in known],
        })
    return results


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="G2 giai doan 1: kiem cau truc goi OOXML (.docx/.xlsx/.pptx).")
    parser.add_argument("files", nargs="*", type=Path,
                        help="tep OOXML can kiem tra")
    parser.add_argument("--json", action="store_true",
                        help="in ket qua dang JSON thay vi text")
    parser.add_argument("--baseline", type=Path, default=None,
                        help="tep JSON baseline loi cu da biet "
                             "({basename: [ma_loi, ...]}); loi trong baseline "
                             "khong lam hong cong")
    args = parser.parse_args(argv)
    if not args.files:
        parser.print_usage(sys.stderr)
        print("check_package: can it nhat mot tep de kiem tra",
              file=sys.stderr)
        return 2
    for path in args.files:
        if not path.exists():
            print(f"check_package: khong tim thay tep: {path}", file=sys.stderr)
            return 2
    baseline = load_baseline(args.baseline) if args.baseline else {}
    results = check_paths(args.files, baseline)
    failed = [r for r in results if not r["ok"]]
    if args.json:
        payload = results[0] if len(results) == 1 else {"files": results}
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    else:
        for result in results:
            for item in result["errors"]:
                print(f"ERROR {item['code']} [{item['part']}] {item['detail']}")
            for item in result["known"]:
                print(f"KNOWN {item['code']} [{item['part']}] {item['detail']}")
            total_new = len(result["errors"])
            total_known = len(result["known"])
            print(f"check_package: {result['path']}: {total_new} loi moi, "
                  f"{total_known} loi da biet (baseline)")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
