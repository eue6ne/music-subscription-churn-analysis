import os
from pathlib import Path

import matplotlib.pyplot as plt
import pandas as pd
import seaborn as sns
from dotenv import load_dotenv
from sqlalchemy import create_engine

load_dotenv()

FIG_DIR = Path("figures")
FIG_DIR.mkdir(exist_ok = True)

engine = create_engine(
    "postgresql+psycopg2://"
    f"{os.getenv('DB_USER')}@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
)

df = pd.read_sql("SELECT * FROM cohort_retention", engine)
df["cohort_month"] = pd.to_datetime(df["cohort_month"])

# 분석 대상은 2016-01 이후 코호트 (2015년은 기존 가입자가 섞인 준비 기간)
df = df[df["cohort_month"] >= "2016-01-01"]

# 1) 코호트 유지율 히트맵
pivot = df.pivot(index = "cohort_month", columns = "month_offset", values = "retention_pct")
pivot.index = pivot.index.strftime("%Y-%m")
pivot = pivot.loc[:, pivot.columns <= 12]

fig, ax = plt.subplots(figsize = (12, 7))
sns.heatmap(
    pivot,
    annot = True,
    fmt = ".0f",
    cmap = "Blues",
    vmin = 0,
    vmax = 100,
    cbar_kws = {"label": "Retention (%)"},
    ax = ax,
)
ax.set_title("Monthly Cohort Retention (cohorts from 2016-01)")
ax.set_xlabel("Months since first subscription")
ax.set_ylabel("Cohort (first subscription month)")
fig.tight_layout()
fig.savefig(FIG_DIR / "cohort_retention_heatmap.png", dpi = 150)

# 2) 코호트 크기 vs M1 유지율
size = df[df["month_offset"] == 0].set_index("cohort_month")["cohort_size"]
m1 = df[df["month_offset"] == 1].set_index("cohort_month")["retention_pct"].reindex(size.index)
labels = size.index.strftime("%Y-%m")

fig, ax1 = plt.subplots(figsize = (12, 5))
ax1.bar(labels, size.values, color = "lightsteelblue")
ax1.set_ylabel("Cohort size (users)")
ax1.tick_params(axis = "x", rotation = 60)
ax2 = ax1.twinx()
ax2.plot(labels, m1.values, color = "crimson", marker = "o")
ax2.set_ylabel("M1 retention (%)")
ax2.set_ylim(0, 100)
ax1.set_title("Cohort Size vs 1-Month Retention")
fig.tight_layout()
fig.savefig(FIG_DIR / "cohort_size_vs_m1.png", dpi = 150)

print("saved:", sorted(p.name for p in FIG_DIR.glob("*.png")))