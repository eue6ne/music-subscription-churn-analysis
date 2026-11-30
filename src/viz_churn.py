import os
from pathlib import Path

import matplotlib.pyplot as plt
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine

load_dotenv()

FIG_DIR = Path("figures")
FIG_DIR.mkdir(exist_ok = True)

engine = create_engine(
    "postgresql+psycopg2://"
    f"{os.getenv('DB_USER')}@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
)


def kaplan_meier(durations, events):
    """Kaplan-Meier 생존함수. t = 0에서 S = 1로 시작한다."""
    df = pd.DataFrame({"t": durations, "e": events})
    grouped = df.groupby("t")["e"].agg(["sum", "count"])
    at_risk = len(df) - grouped["count"].cumsum().shift(fill_value = 0)
    surv = (1 - grouped["sum"] / at_risk).cumprod()
    return pd.concat([pd.Series({0: 1.0}), surv])


# 1) 진입 유형별 첫 구독 구간 생존곡선
feat = pd.read_sql("SELECT * FROM churn_features", engine)

fig, ax = plt.subplots(figsize = (9, 5))
for entry_type, color in [("paid_first", "steelblue"), ("free_first", "crimson")]:
    sub = feat[feat["entry_type"] == entry_type]
    surv = kaplan_meier(sub["duration_days"], sub["event"])
    ax.step(
        surv.index,
        surv.values,
        where = "post",
        color = color,
        label = f"{entry_type} (n = {len(sub):,})",
    )
ax.set_xlim(0, 365)
ax.set_ylim(0, 1.02)
ax.set_xlabel("Days since first subscription")
ax.set_ylabel("Share still in first subscription spell")
ax.set_title("Kaplan-Meier: First Spell Survival (cohorts from 2016-01)")
ax.legend()
ax.grid(alpha = 0.3)
fig.tight_layout()
fig.savefig(FIG_DIR / "survival_by_entry_type.png", dpi = 150)

# 2) 진입 유형별 첫 갱신 이탈률
fac = pd.read_sql("SELECT * FROM churn_by_factor", engine)
fac["churn_pct"] = fac["churn_pct"].astype(float)

et = fac[fac["factor"] == "entry_type"].sort_values("level")
fig, ax = plt.subplots(figsize = (5, 4))
ax.bar(
    et["level"],
    et["churn_pct"],
    color = et["level"].map({"free_first": "crimson", "paid_first": "steelblue"}),
)
for x, v, n in zip(et["level"], et["churn_pct"], et["n_users"]):
    ax.text(x, v + 1, f"{v:.1f}%\n(n = {n:,})", ha = "center")
ax.set_ylim(0, 110)
ax.set_ylabel("First-renewal churn (%)")
ax.set_title("First-Renewal Churn by Entry Type")
fig.tight_layout()
fig.savefig(FIG_DIR / "churn_by_entry_type.png", dpi = 150)

# 3) 유료 시작 사용자의 요인별 첫 갱신 이탈률
factors = [
    "is_auto_renew",
    "plan_len_group",
    "payment_method_id",
    "registered_via",
    "age_group",
]
overall = fac[(fac["factor"] == "entry_type") & (fac["level"] == "paid_first")]["churn_pct"].iloc[0]

fig, axes = plt.subplots(2, 3, figsize = (15, 8))
for ax, factor in zip(axes.flatten(), factors):
    sub = fac[fac["factor"] == factor].sort_values("churn_pct")
    ax.barh(sub["level"], sub["churn_pct"], color = "steelblue")
    ax.axvline(overall, color = "gray", linestyle = "--", linewidth = 1)
    for y, (v, n) in enumerate(zip(sub["churn_pct"], sub["n_users"])):
        ax.text(v + 0.5, y, f"{v:.0f}% (n = {n:,})", va = "center", fontsize = 8)
    ax.set_title(factor)
    ax.set_xlim(0, 100)
    ax.set_xlabel("First-renewal churn (%)")
axes.flatten()[-1].axis("off")
fig.suptitle("First-Renewal Churn by Factor (paid-first users, dashed line = overall)")
fig.tight_layout()
fig.savefig(FIG_DIR / "churn_by_factor.png", dpi = 150)

print("saved:", sorted(p.name for p in FIG_DIR.glob("*.png")))