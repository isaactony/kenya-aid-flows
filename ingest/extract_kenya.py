"""Pull every IATI activity that involves Kenya out of the IATI Bulk Data Service zip.

Usage: python -I ingest/extract_kenya.py data/raw/iati-bulk/iati-data.zip data/raw/iati-kenya

An activity is kept when Kenya (KE) is a recipient country of the activity itself or of any of its
transactions. Each kept activity is written unchanged, so the output is still IATI XML: one file per
source dataset, under the same <iati-activities> root attributes as the original. A manifest records
every dataset in the zip, how many activities it holds and how many involve Kenya, and any file that
could not be parsed.
"""
import csv
import sys
import zipfile
from pathlib import Path
from xml.sax.saxutils import quoteattr

from lxml import etree

KENYA_ACTIVITY = etree.XPath("recipient-country[@code='KE' or @code='ke'] | transaction/recipient-country[@code='KE' or @code='ke']")


def kenya_activities(data):
    """Yield (root attributes, activity element) for every Kenyan activity in one dataset."""
    root_attrs = None
    for event, el in etree.iterparse(_Bytes(data), events=("start", "end"), recover=True, huge_tree=True,
                                     resolve_entities=False, no_network=True):
        tag = etree.QName(el).localname if isinstance(el.tag, str) else None
        if event == "start":
            if tag == "iati-activities" and root_attrs is None:
                root_attrs = dict(el.attrib)
            continue
        if tag != "iati-activity":
            continue
        yield root_attrs or {}, el if KENYA_ACTIVITY(el) else None
        parent = el.getparent()
        el.clear()
        if parent is not None:
            while el.getprevious() is not None:
                del parent[0]


class _Bytes:
    """A file-like wrapper so iterparse can read bytes already in memory."""
    def __init__(self, data):
        self.data, self.pos = data, 0

    def read(self, n=-1):
        if n is None or n < 0:
            n = len(self.data) - self.pos
        chunk = self.data[self.pos:self.pos + n]
        self.pos += len(chunk)
        return chunk


def main(zip_path, out_dir):
    out = Path(out_dir)
    (out / "datasets").mkdir(parents=True, exist_ok=True)
    rows = []
    with zipfile.ZipFile(zip_path) as z:
        members = [m for m in z.infolist() if m.filename.lower().endswith(".xml")]
        for i, m in enumerate(members, 1):
            data = z.read(m)
            name = m.filename.replace("\\", "/")
            dataset = Path(name).stem
            row = {"member": name, "dataset": dataset, "bytes": len(data), "activities": 0, "kenya_activities": 0, "error": ""}
            # Most datasets never mention Kenya, so skip parsing them entirely.
            if b'"KE"' not in data and b"'KE'" not in data and b'"ke"' not in data:
                row["activities"] = data.count(b"<iati-activity ") + data.count(b"<iati-activity>")
                rows.append(row)
                continue
            kept, attrs = [], {}
            try:
                for attrs, el in kenya_activities(data):
                    row["activities"] += 1
                    if el is not None:
                        kept.append(etree.tostring(el, encoding="unicode"))
            except etree.XMLSyntaxError as e:
                row["error"] = str(e)[:200]
            row["kenya_activities"] = len(kept)
            if kept:
                open_tag = "<iati-activities" + "".join(f" {k}={quoteattr(v)}" for k, v in attrs.items() if "}" not in k) + ">"
                with open(out / "datasets" / f"{dataset}.xml", "w", encoding="utf-8") as f:
                    f.write('<?xml version="1.0" encoding="UTF-8"?>\n' + open_tag + "\n")
                    for activity in kept:
                        f.write(activity.strip() + "\n")
                    f.write("</iati-activities>\n")
            rows.append(row)
            if i % 1000 == 0:
                print(f"{i:,} of {len(members):,} datasets, {sum(r['kenya_activities'] for r in rows):,} Kenyan activities", flush=True)
    with open(out / "manifest.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    kept = [r for r in rows if r["kenya_activities"]]
    print(f"{len(rows):,} datasets read, {len(kept):,} with Kenyan activities, "
          f"{sum(r['kenya_activities'] for r in rows):,} activities kept, {sum(1 for r in rows if r['error'])} with parse errors")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
