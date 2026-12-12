# Aid flows to Kenya by county

Every aid activity in Kenya pulled out of the IATI bulk data, about 24,500 activities from 982 publisher files,
with their spending from 2019 to 2025 followed to counties and compared with poverty.

Write-up: https://isaactony.github.io/projects/kenya-aid-flows/

## Sources

| Data | Source | Licence |
| --- | --- | --- |
| Every IATI publisher's activity files, downloaded 2026-12-12 (816 MB zip) | IATI Bulk Data Service | set by each publisher, almost all open |
| Dataset and publisher indices | IATI Bulk Data Service | as above |
| IATI codelists, version 2.03 | iatistandard.org | open |
| Global MPI for Kenya by county (DHS 2022) | OPHI via HDX | CC0 |
| Population by county, 2019 census | KNBS via OCHA COD-PS on HDX | CC BY-IGO |
| County boundaries | OCHA COD-AB via HDX | CC BY-IGO |
| Official exchange rates (PA.NUS.FCRF) | World Bank | CC BY 4.0 |
| SDR per US dollar | IMF exchange rate data (SDMX API) | IMF terms |
| County health access and rainy seasons | my earlier health access and maize projects | |

The files are not in this repository. `data/raw/SHA256SUMS` lists the exact versions used.

## How it fits together

- `ingest/extract_kenya.py` streams through the bulk zip with lxml and keeps every activity that names Kenya as a
  recipient country, on the activity or on a transaction. It writes one file per dataset plus a manifest.
- `ingest/load_raw.py` loads every source into a `raw` schema (each activity as one XML document) and records
  each source's SHA-256 so unchanged files are skipped.
- `dbt/` builds everything else in Postgres 16 with PostGIS 3.7:
  - the staging models parse the XML with Postgres `xmltable` into activities, transactions, sectors, locations
    and related activities, keeping the latest copy of activities published more than once
  - `int_fx_rates` combines World Bank rates with the IMF's SDR rate
  - `int_activity_kenya_share` works out how much of each activity is Kenya's
  - `int_spend_transactions` marks disbursements passed on to other IATI publishers so they are not counted twice
  - `int_location_counties` places each location in a county by its point or its name, and treats country-centre
    points as Kenya as a whole
  - `mart_county_aid`, `mart_publisher_reporting`, `mart_pass_through` and `mart_data_quality_issues` feed the
    dashboards and the article
- Tests check that county and sector shares add up to one, that every split keeps the original total, that net
  equals gross minus passed on, and that less than 0.5% of spending lacks an exchange rate.
- `metabase/` defines four dashboards as YAML and deploys them through the Metabase API.
- `analysis/charts.py` draws the article's charts and `analysis/export_csv.py` writes its download files.

## Running it

```bash
docker compose up -d
python -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -I ingest/extract_kenya.py data/raw/iati-bulk/iati-data.zip data/raw/iati-kenya
.venv/bin/python -I ingest/load_raw.py data/raw
set -a && . ./.env && set +a && (cd dbt && ../.venv/bin/dbt build --profiles-dir .)
.venv/bin/python -I metabase/connect.py
.venv/bin/python -I metabase/deploy.py --prune
.venv/bin/python -I analysis/charts.py docs/charts
```

The source files go in `data/raw/` under the names in `SHA256SUMS`.
`.env` needs `WAREHOUSE_PASSWORD`, `METABASE_READER_PASSWORD`, `MB_URL` and `MB_API_KEY`.
