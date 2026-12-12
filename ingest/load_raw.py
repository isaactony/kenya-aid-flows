"""Load the downloaded source files into the warehouse's raw schema, as delivered.

Usage: python -I ingest/load_raw.py data/raw

Every value is stored as text so a malformed value can never stop a load. IATI activities are stored as
their original XML, one row per activity, and parsed in dbt with Postgres's xpath(). Boundaries are stored
as WKT. Each source's SHA-256 goes into raw._loads, and an unchanged source is skipped. For a folder the
hash covers every file in it, in name order.
"""
import csv
import hashlib
import io
import json
import os
import re
import sys
import zipfile
from pathlib import Path

import geopandas as gpd
import psycopg
from dotenv import load_dotenv
from lxml import etree

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / ".env")


def connect():
    return psycopg.connect(
        host=os.environ["WAREHOUSE_HOST"], port=os.environ["WAREHOUSE_PORT"],
        dbname=os.environ["WAREHOUSE_DB"], user=os.environ["WAREHOUSE_USER"],
        password=os.environ["WAREHOUSE_PASSWORD"],
    )


def sha256(paths):
    h = hashlib.sha256()
    for path in paths:
        with open(path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
    return h.hexdigest()


def copy_rows(cur, table, columns, rows):
    """Replace a raw table's contents with rows of text values."""
    cols = ", ".join(f'"{c}"' for c in columns)
    cur.execute(f"drop table if exists raw.{table}")
    cur.execute(f"create table raw.{table} ({', '.join(f'{chr(34)}{c}{chr(34)} text' for c in columns)})")
    n = 0
    with cur.copy(f"copy raw.{table} ({cols}) from stdin") as cp:
        for r in rows:
            cp.write_row([None if v is None or v == "" else str(v) for v in r])
            n += 1
    return n


def csv_file(path):
    f = open(path, newline="", encoding="utf-8-sig")
    reader = csv.reader(f)
    header = [h.strip().lower().replace(" ", "_") or f"column_{i}" for i, h in enumerate(next(reader), 1)]
    return header, reader


def iati_activities(folder):
    """One row per activity: the dataset it came from, its position there, its identifier and its XML."""
    def rows():
        for path in sorted(Path(folder, "datasets").glob("*.xml")):
            tree = etree.parse(str(path), etree.XMLParser(recover=True, huge_tree=True, resolve_entities=False, no_network=True))
            root = tree.getroot()
            for i, el in enumerate(root.iterchildren("iati-activity"), 1):
                ident = (el.findtext("iati-identifier") or "").strip()
                yield (path.stem, i, root.get("version"), ident, el.get("last-updated-datetime"),
                       etree.tostring(el, encoding="unicode"))
    return ["dataset", "position", "iati_version", "iati_identifier", "last_updated", "activity_xml"], rows()


def iati_files(folder):
    return sorted(Path(folder, "datasets").glob("*.xml"))


def bulk_datasets(path):
    """The Bulk Data Service's index: every registered dataset, its publisher, licence and source URL."""
    records = json.load(open(path))["datasets"]
    def rows():
        for r in records:
            good = r.get("last_known_good_dataset") or {}
            yield (r["short_name"], r.get("reporting_org_short_name"), r.get("licence_id"), r.get("source_url"),
                   good.get("downloaded"), good.get("hash"))
    return ["dataset", "publisher", "licence_id", "source_url", "downloaded", "sha1"], rows()


def reporting_orgs(path):
    records = json.load(open(path))["reporting_orgs"]
    return ["publisher", "organisation_identifier", "name", "organisation_type", "hq_country", "reporting_source_type"], (
        (r["short_name"], r["organisation_identifier"], r["human_readable_name"], r.get("organisation_type"),
         r.get("hq_country"), r.get("reporting_source_type")) for r in records)


def codelists(folder):
    def rows():
        for path in sorted(Path(folder).glob("*.json")):
            for r in json.load(open(path))["data"]:
                yield path.stem, r["code"], r.get("name"), r.get("category"), r.get("status")
    return ["codelist", "code", "name", "category", "status"], rows()


def worldbank(path):
    records = json.load(open(path))[1]
    return ["indicator", "country", "country_name", "year", "value"], (
        (r["indicator"]["id"], r["countryiso3code"], r["country"]["value"], r["date"], r["value"]) for r in records)


def boundaries(path):
    with zipfile.ZipFile(path) as z:
        g = gpd.read_file(io.BytesIO(z.read(next(n for n in z.namelist() if n.endswith("admin1.geojson")))))
    return ["pcode", "name", "source_code", "geometry_wkt"], (
        (r["adm1_pcode"], r["adm1_name"], r["adm1_srcid"], r.geometry.wkt) for _, r in g.iterrows())


def imf_sdr(path):
    """IMF exchange rates (ER dataflow): SDRs per US dollar, annual period average, from SDMX XML."""
    text = open(path).read()
    obs = re.findall(r"<(?:\w+:)?Obs\b([^>]*)/?>", text)
    def attr(a, name):
        m = re.search(name + r'="([^"]+)"', a)
        return m.group(1) if m else None
    return ["year", "sdr_per_usd"], ((attr(a, "TIME_PERIOD"), attr(a, "OBS_VALUE")) for a in obs)


SOURCES = [
    ("iati-kenya", "iati_activities", iati_activities, iati_files),
    ("iati-kenya/manifest.csv", "iati_extract_manifest", csv_file, None),
    ("iati-bulk/datasets-full.json", "iati_datasets", bulk_datasets, None),
    ("iati-bulk/reporting-orgs.json", "iati_reporting_orgs", reporting_orgs, None),
    ("iati-codelists", "iati_codelists", codelists, lambda p: sorted(Path(p).glob("*.json"))),
    ("worldbank/fx_lcu_per_usd.json", "worldbank_fx", worldbank, None),
    ("imf/sdr_per_usd.xml", "imf_sdr", imf_sdr, None),
    ("hdx/ken_mpi.csv", "ophi_mpi", csv_file, None),
    ("hdx/ken_admpop_adm1_2019.csv", "knbs_population", csv_file, None),
    ("hdx/ken_admin_boundaries.geojson.zip", "admin_boundaries", boundaries, None),
    ("portfolio/county_access.csv", "portfolio_health_access", csv_file, None),
    ("portfolio/county_seasons.csv", "portfolio_county_seasons", csv_file, None),
]


def main(raw_dir):
    raw_dir = Path(raw_dir)
    with connect() as conn, conn.cursor() as cur:
        cur.execute("create table if not exists raw._loads (source text, table_name text, sha256 text, bytes bigint,"
                    " file_count int, row_count bigint, loaded_at timestamptz default now(), primary key (source, table_name))")
        for source, table, reader, lister in SOURCES:
            path = raw_dir / source
            files = lister(path) if lister else [path] if path.exists() else []
            if not files:
                print(f"skip  {source}: not downloaded")
                continue
            digest = sha256(files)
            cur.execute("select sha256 from raw._loads where source = %s and table_name = %s", (source, table))
            if (row := cur.fetchone()) and row[0] == digest:
                print(f"same  {source} -> raw.{table}")
                continue
            columns, rows = reader(path)
            n = copy_rows(cur, table, columns, rows)
            cur.execute("insert into raw._loads (source, table_name, sha256, bytes, file_count, row_count)"
                        " values (%s, %s, %s, %s, %s, %s) on conflict (source, table_name) do update set"
                        " sha256 = excluded.sha256, bytes = excluded.bytes, file_count = excluded.file_count,"
                        " row_count = excluded.row_count, loaded_at = now()",
                        (source, table, digest, sum(f.stat().st_size for f in files), len(files), n))
            conn.commit()
            print(f"load  {source} -> raw.{table}: {n:,} rows from {len(files)} file(s)")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ROOT / "data" / "raw")
