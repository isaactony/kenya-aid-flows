"""Draw the article's charts and map from the warehouse.

Usage: python -I analysis/charts.py docs/charts

Colours: blue for grants, orange for loans or for the one bar a chart is about (always labelled),
and a single blue ramp for the county map. Every chart has a plain title and a source line.
"""
import os
import sys
import warnings
from pathlib import Path

import geopandas as gpd
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402
import psycopg  # noqa: E402
from dotenv import load_dotenv  # noqa: E402
from matplotlib.colors import BoundaryNorm, ListedColormap  # noqa: E402
from matplotlib.patches import Patch  # noqa: E402

warnings.filterwarnings("ignore", message="pandas only supports SQLAlchemy")
ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / ".env")

INK, INK_2, RULE = "#191919", "#666666", "#e3e3e0"
BLUE, ORANGE, MUTED, GREY = "#2370cd", "#f47230", "#b6d5f8", "#c9c9c6"
RAMP = ["#84b9f3", "#519ced", "#2370cd", "#1757ac", "#0e3d7e"]
IATI = "Spending: IATI data published by each funder, disbursements and expenditures 2019-2025, net of money passed between publishers."
NEED = "Poverty: OPHI Global MPI (DHS 2022). Population: KNBS 2019 census."

plt.rcParams.update({
    "font.family": "sans-serif",
    "font.sans-serif": ["Helvetica Neue", "Helvetica", "Arial", "DejaVu Sans"],
    "font.size": 10, "text.color": INK, "axes.labelcolor": INK_2, "xtick.color": INK_2, "ytick.color": INK_2,
    "axes.edgecolor": RULE, "figure.dpi": 100, "savefig.dpi": 200,
})


def query(sql):
    with psycopg.connect(host=os.environ["WAREHOUSE_HOST"], port=os.environ["WAREHOUSE_PORT"],
                         dbname=os.environ["WAREHOUSE_DB"], user=os.environ["WAREHOUSE_USER"],
                         password=os.environ["WAREHOUSE_PASSWORD"]) as conn:
        return pd.read_sql(sql, conn)


def titles(fig, title, subtitle, source):
    h = fig.get_figheight()
    fig.text(0.02, 1 - 0.12 / h, title, fontsize=14, fontweight="bold", va="top")
    fig.text(0.02, 1 - 0.42 / h, subtitle, fontsize=10, color=INK_2, va="top")
    fig.text(0.02, 0.015, source, fontsize=8, color=INK_2, va="bottom", wrap=True)


def plain_axes(ax, grid_axis="y"):
    ax.spines[["top", "right", "left"]].set_visible(False)
    ax.grid(axis=grid_axis, color=RULE, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.tick_params(length=0)


def spend_by_year(out):
    d = query("""select year, case when finance_group in ('Grant', 'Loan') then finance_group else 'Other' end as kind,
                        sum(net_usd) / 1e9 as bn
                 from marts.mart_spend_yearly group by 1, 2""")
    d = d.pivot(index="year", columns="kind", values="bn").fillna(0).sort_index()
    fig, ax = plt.subplots(figsize=(9, 4.8))
    fig.subplots_adjust(left=0.07, right=0.97, top=0.76, bottom=0.13)
    x = d.index.astype(int)
    ax.bar(x, d["Grant"], width=0.62, color=BLUE, edgecolor="white", linewidth=1.5, label="Grants")
    ax.bar(x, d["Loan"], width=0.62, bottom=d["Grant"], color=ORANGE, edgecolor="white", linewidth=1.5, label="Loans")
    ax.bar(x, d["Other"], width=0.62, bottom=d["Grant"] + d["Loan"], color=GREY, edgecolor="white", linewidth=1.5,
           label="Equity, guarantees or not given")
    for yr, total in (d.sum(axis=1)).items():
        ax.text(yr, total + 0.06, f"${total:.1f}bn", ha="center", va="bottom", fontsize=9, color=INK)
    ax.set_xticks(x)
    ax.set_ylabel("USD billion, current prices")
    ax.set_ylim(0, 5)
    plain_axes(ax)
    ax.legend(loc="lower left", frameon=False, ncol=3, bbox_to_anchor=(0, 1.0))
    titles(fig, "Aid spending in Kenya by year",
           "Net disbursements and expenditures reported to IATI, split by type of finance",
           "Source: " + IATI + " 2025 is not yet complete for every publisher.")
    fig.savefig(out / "spend_by_year.png")
    plt.close(fig)


def where_grants_go(out):
    g = query("select geography, sum(grant_usd) / 1e9 as bn from marts.mart_activities group by 1")
    c = query("""select sum(placed_grant_usd) filter (where county_code = 47) / 1e9 as nairobi,
                        sum(placed_grant_usd) filter (where county_code <> 47) / 1e9 as rest
                 from marts.mart_county_aid""").iloc[0]
    g = dict(zip(g.geography, g.bn))
    rows = [
        ("No location given", g.get("No location given", 0), MUTED),
        ("Nairobi", c.nairobi, MUTED),
        ("The other 46 counties", c.rest, ORANGE),
        ("Kenya as a whole", g.get("Kenya as a whole", 0), MUTED),
        ("Places that could not be matched", g.get("Locations that are not in Kenya or could not be placed", 0), MUTED),
    ]
    total = sum(r[1] for r in rows)
    fig, ax = plt.subplots(figsize=(9, 4.2))
    fig.subplots_adjust(left=0.27, right=0.95, top=0.8, bottom=0.2)
    y = range(len(rows))[::-1]
    ax.barh(list(y), [r[1] for r in rows], color=[r[2] for r in rows], height=0.6)
    for yi, (label, v, _) in zip(y, rows):
        ax.text(v + 0.08, yi, f"${v:.1f}bn  ({v / total:.0%})", va="center", fontsize=9.5)
    ax.set_yticks(list(y))
    ax.set_yticklabels([r[0] for r in rows], fontsize=10)
    ax.set_xlim(0, 9.4)
    ax.set_xlabel("USD billion of grants, 2019-2025")
    plain_axes(ax, "x")
    titles(fig, "Where grant money to Kenya is said to go",
           f"${total:.1f}bn of grants, by the locations each activity names (split equally between counties)",
           "Source: " + IATI)
    fig.savefig(out / "where_grants_go.png")
    plt.close(fig)


def county_map(out):
    shapes = gpd.GeoDataFrame.from_postgis(
        "select county_code, county_name, geom from staging.stg_boundaries__counties",
        psycopg.connect(host=os.environ["WAREHOUSE_HOST"], port=os.environ["WAREHOUSE_PORT"],
                        dbname=os.environ["WAREHOUSE_DB"], user=os.environ["WAREHOUSE_USER"],
                        password=os.environ["WAREHOUSE_PASSWORD"]), geom_col="geom")
    d = query("select county_code, grant_usd_per_person from marts.mart_county_aid")
    m = shapes.merge(d, on="county_code")
    bins = [0, 10, 25, 50, 100, 1000]
    labels = [r"Under \$10", r"\$10 to \$25", r"\$25 to \$50", r"\$50 to \$100", r"\$100 or more"]
    fig, ax = plt.subplots(figsize=(7.5, 8))
    fig.subplots_adjust(left=0.02, right=0.98, top=0.86, bottom=0.06)
    m.plot(ax=ax, column="grant_usd_per_person", cmap=ListedColormap(RAMP), norm=BoundaryNorm(bins, 5),
           edgecolor="white", linewidth=0.6)
    for name in ["Turkana", "Garissa", "Mandera", "Wajir", "Kakamega", "Marsabit"]:
        p = m.loc[m.county_name == name].geometry.representative_point().iloc[0]
        ax.annotate(name, (p.x, p.y), ha="center", fontsize=8.5,
                    color="white" if m.loc[m.county_name == name, "grant_usd_per_person"].iloc[0] >= 25 else INK)
    p = m.loc[m.county_name == "Nairobi"].geometry.representative_point().iloc[0]
    ax.annotate("Nairobi", (p.x, p.y), xytext=(p.x - 1.6, p.y - 0.9), fontsize=8.5, color=INK, ha="right",
                arrowprops=dict(arrowstyle="-", color=INK_2, linewidth=0.7))
    ax.set_axis_off()
    ax.legend(handles=[Patch(color=c, label=label) for c, label in zip(RAMP, labels)], loc="lower left",
              frameon=False, title="Grants per person", title_fontsize=9, fontsize=9)
    titles(fig, "Grants per person by county", "Grants placed in each county, 2019-2025, divided by its 2019 population",
           "Source: IATI publishers' activity locations. Population: KNBS 2019 census. Boundaries: OCHA.")
    fig.savefig(out / "county_map.png")
    plt.close(fig)


def grants_against_poverty(out):
    d = query("""select county_name, poor_share * 100 as poor, grant_usd_per_person as gpp, population
                 from marts.mart_county_aid where county_code <> 47""")
    fig, ax = plt.subplots(figsize=(9, 5.6))
    fig.subplots_adjust(left=0.08, right=0.97, top=0.82, bottom=0.14)
    ax.scatter(d.poor, d.gpp, s=d.population / 18000, color=BLUE, alpha=0.75, edgecolor="white", linewidth=1)
    offsets = {"Tana River": (4, -13), "Samburu": (6, 4), "Marsabit": (-8, 5), "West Pokot": (6, -10)}
    for _, r in d.iterrows():
        if r.gpp > 60 or r.poor > 60 or r.county_name == "Kakamega":
            dx, dy = offsets.get(r.county_name, (6, 3))
            ax.annotate(r.county_name, (r.poor, r.gpp), xytext=(dx, dy), textcoords="offset points", fontsize=8.5,
                        color=INK, ha="right" if dx < 0 else "left")
    ax.set_xlabel("Share of people who are multidimensionally poor (%)")
    ax.set_ylabel("Grants per person, USD")
    ax.set_xlim(0, 90)
    ax.set_ylim(0, 400)
    plain_axes(ax)
    r = d[["poor", "gpp"]].corr().iloc[0, 1]
    titles(fig, "Poorer counties get more, with wide gaps",
           f"Grants per person against the poverty rate, 46 counties outside Nairobi (r = {r:.2f}, dots sized by population)",
           "Source: " + NEED + " Grants: IATI activity locations, 2019-2025.")
    fig.savefig(out / "grants_against_poverty.png")
    plt.close(fig)


def publisher_reporting(out):
    d = query("""select publisher_name, net_usd / 1e9 as bn, share_in_counties
                 from marts.mart_publisher_reporting order by net_usd desc limit 15""")
    short = {
        "United States Agency for International Development (USAID)": "USAID",
        "United States Health and Human Services": "US Health and Human Services",
        "The Global Fund to Fight AIDS, Tuberculosis and Malaria": "Global Fund",
        "United Nations World Food Programme (WFP)": "WFP",
        "United Nations High Commissioner for Refugees (UNHCR)": "UNHCR",
        "United Nations Children's Fund (UNICEF)": "UNICEF",
        "Germany - Ministry for Economic Cooperation and Development": "Germany (BMZ)",
        "United States Department of State": "US State Department",
        "UK - Foreign, Commonwealth and Development Office": "UK (FCDO)",
        "Sweden, through Swedish International Development Cooperation Agency": "Sweden (Sida)",
        "European Commission - International Partnerships": "European Commission",
        "British International Investment plc": "British International Investment",
    }
    d["name"] = d.publisher_name.map(lambda n: "Sweden (Sida)" if n.startswith("Sweden") else short.get(n, n))
    d = d.iloc[::-1]
    fig, ax = plt.subplots(figsize=(9, 6.2))
    fig.subplots_adjust(left=0.3, right=0.95, top=0.85, bottom=0.14)
    colours = [BLUE if s >= 0.5 else ORANGE for s in d.share_in_counties]
    ax.barh(d.name, d.share_in_counties * 100, color=colours, height=0.6)
    for i, (s, bn) in enumerate(zip(d.share_in_counties, d.bn)):
        ax.text(s * 100 + 1.5, i, f"{s:.0%}   (${bn:.1f}bn spent)", va="center", fontsize=8.5, color=INK_2)
    ax.set_xlim(0, 125)
    ax.set_xticks([0, 25, 50, 75, 100])
    ax.set_xlabel("Share of net spending in activities that name a county (%)")
    plain_axes(ax, "x")
    ax.legend(handles=[Patch(color=BLUE, label="Half or more placed"), Patch(color=ORANGE, label="Less than half placed")],
              loc="lower right", frameon=False, fontsize=9)
    titles(fig, "Which funders say where their money goes",
           "The 15 largest publishers of spending in Kenya, 2019-2025",
           "Source: " + IATI)
    fig.savefig(out / "publisher_reporting.png")
    plt.close(fig)


def main(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    for f in (spend_by_year, where_grants_go, county_map, grants_against_poverty, publisher_reporting):
        f(out)
        print("drew", f.__name__)


if __name__ == "__main__":
    main(sys.argv[1])
