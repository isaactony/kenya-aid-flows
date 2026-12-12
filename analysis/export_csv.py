"""Export the article's download files from the marts. Usage: python -I analysis/export_csv.py <out dir>"""
import os
import sys
from pathlib import Path

import psycopg
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / ".env")

EXPORTS = {
    "county_aid": """select county_code, county_name, population, round(poor_share::numeric, 3) as poor_share, round(mpi::numeric, 3) as mpi,
        round(poor_people) as poor_people, round(placed_usd) as placed_usd, round(placed_grant_usd) as placed_grant_usd,
        round(placed_loan_usd) as placed_loan_usd, round(grant_usd_per_person::numeric, 2) as grant_usd_per_person,
        round(grant_usd_per_poor_person::numeric, 2) as grant_usd_per_poor_person, activities, publishers
        from marts.mart_county_aid order by county_code""",
    "county_sector_aid": """select county_code, county_name, sector_group, finance_group, round(placed_usd) as placed_usd
        from marts.mart_county_sector_aid order by county_code, sector_group, finance_group""",
    "spend_by_publisher_year": """select reporting_org_ref, publisher_name, publisher_group, year, finance_group,
        round(sum(gross_usd)) as gross_usd, round(sum(passed_on_usd)) as passed_on_usd, round(sum(net_usd)) as net_usd,
        count(distinct iati_identifier) as activities
        from marts.mart_spend_yearly group by 1, 2, 3, 4, 5 order by 2, 4, 5""",
    "activities": """select iati_identifier, reporting_org_ref, publisher_name, publisher_group, title, is_humanitarian,
        kenya_share_method, geography, n_counties, main_sector_group, main_sector, round(net_usd) as net_usd,
        round(grant_usd) as grant_usd, round(loan_usd) as loan_usd, round(passed_on_usd) as passed_on_usd
        from marts.mart_activities where net_usd <> 0 or passed_on_usd <> 0 order by net_usd desc""",
    "sector_spend": """select year, publisher_name, publisher_group, finance_group, sector_group, sector, round(sum(net_usd)) as net_usd
        from marts.mart_sector_spend group by 1, 2, 3, 4, 5, 6 having round(sum(net_usd)) <> 0 order by 1, 2, 5, 6""",
    "publisher_reporting": """select reporting_org_ref, publisher_name, publisher_group, round(net_usd) as net_usd, round(gross_usd) as gross_usd,
        spending_activities, round(share_in_counties::numeric, 3) as share_in_counties,
        round(share_with_sector::numeric, 3) as share_with_sector,
        round(share_disbursed_with_receiver::numeric, 3) as share_disbursed_with_receiver,
        round(share_disbursed_traceable::numeric, 3) as share_disbursed_traceable
        from marts.mart_publisher_reporting order by net_usd desc""",
    "pass_through": """select year, from_ref, from_publisher, to_ref, to_publisher, link, round(usd) as usd, transactions
        from marts.mart_pass_through order by usd desc""",
    "data_quality_issues": "select * from marts.mart_data_quality_issues order by issue, publisher",
}


def main(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    with psycopg.connect(host=os.environ["WAREHOUSE_HOST"], port=os.environ["WAREHOUSE_PORT"], dbname=os.environ["WAREHOUSE_DB"],
                         user=os.environ["WAREHOUSE_USER"], password=os.environ["WAREHOUSE_PASSWORD"]) as conn:
        for name, sql in EXPORTS.items():
            with conn.cursor() as cur, open(out / f"{name}.csv", "wb") as f:
                with cur.copy(f"copy ({sql}) to stdout with csv header") as copy:
                    for chunk in copy:
                        f.write(chunk)
            print(name, sum(1 for _ in open(out / f"{name}.csv")) - 1, "rows", (out / f"{name}.csv").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1])
