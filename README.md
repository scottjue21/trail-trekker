# Trail Trekker — DuckDB + SQLMesh Data Pipeline

## Overview

This project is an end-to-end analytics pipeline for Trail Trekker. It ingests CSV data into a local DuckDB database, standardizes sources in staging views, and builds a dimensional model (facts + dims) that runs on a schedule.

**What’s inside**
- Ingestion to **DuckDB** (`trail_trekker.duckdb`) from local CSVs
- Staging views for `features`, `plans`, and `subscriptions`
- Models: **`dim.dim_plans`** and **`fct.subscription_changes`**
- **Hourly orchestration** via SQLMesh model schedules, executed with a PowerShell script + Task Scheduler

**Tech stack:** DuckDB, SQLMesh, PowerShell, Windows Task Scheduler

_This project was completed as part of Madison Schott’s **Data Pipeline Summer** challenge._

## Problem

Trail Trekker’s growth team wants visibility into **how customers change plans over time**—which plans they switch to/from and when cancellations happen. Additionally, there’s no warehouse or existing orchestration.  

**Goal:** deliver analysis-ready models that summarize subscription changes on an **hourly** cadence.

## About the data

- **Source files:** `customers.csv`, `plans.csv`, `features.csv`, `plan_features.csv`, `subscriptions.csv` (stored locally).
- **Storage:** DuckDB file `trail_trekker.duckdb` in the project folder.
- **Notes & cleaning:**
  - Timestamps arrive as strings → cast to `DATE`/`TIMESTAMP` in staging.
  - Plan metadata (`price`, `max_hikes_per_month`, `photo_storage_gb`) is normalized with `TRY_CAST`.
  - Staging layer enforces consistent column names and basic `NOT NULL` checks.

## Approach

**Ingestion (DuckDB)**
- Open/attach `trail_trekker.duckdb` and load CSVs into **raw** tables with `read_csv_auto`.

**Modeling (SQLMesh)**
- **Staging (VIEWs, no schedule):** `staging.features`, `staging.plans`, `staging.subscriptions`  
  Standardize types, names, and apply simple audits.
- **Dimension (TABLE):** `dim.dim_plans` — plan catalog with normalized numeric and timestamp fields.
- **Fact (TABLE):** `fct.subscription_changes` — one row per plan change or cancellation (cancellations are “changes,” initial sign-ups are not).  
  Classifies **upgrade/downgrade** using plan prices; ensures one event per subscription per day.

**Tests**
- Implemented two unit tests to validate core event logic (one upgrade case, one cancel case).

**Orchestration**
- Hourly runs for the dimension and fact models.
- Staging models are views and are not scheduled.

## Decisions and Roadblocks

- **Orchestration on Windows (cron vs Task Scheduler):**  The challenge’s scheduling instructions assume **cron** (native to macOS). On **Windows**, I initially hit shell/CLI errors because cron and bash semantics aren’t available by default. I adapted the orchestration to native Windows by using a **PowerShell** script that runs `sqlmesh run prod`, triggered **hourly** by **Windows Task Scheduler**.  

  _Guardrails:_ use **absolute paths** (to the venv’s `sqlmesh.exe` and the project directory), pass `-ExecutionPolicy Bypass`, schedule on the **top of the hour**, enable **Run whether user is logged on or not** (and optionally **Wake the computer**), and append logs to `C:\data_pipeline_summer_2025\sqlmesh_run.log`.

- **Materialization:**  Staging models are **VIEWs** (fast, always current); `dim.dim_plans` and `fct.subscription_changes` are **FULL** tables. Incrementalization (`INCREMENTAL_BY_TIME_RANGE` on `change_date`) is a future optimization.

- **Type handling:**  CSV inputs can be messy, so staging uses `TRY_CAST` to coerce numbers/dates without failing runs.

- **Scheduling scope:**  Only **materialized tables** receive cron schedules; staging views remain **unscheduled**.


## Solution and Next Steps

**Summary:** I built an end-to-end analytics pipeline that loads Trail Trekker CSVs into DuckDB, standardizes them in staging views, models a dimension and a fact table, and runs on an hourly schedule.

### Deliverables
- **Storage:** Local DuckDB database (`trail_trekker.duckdb`)
- **Staging (VIEWs):** `staging.features`, `staging.plans`, `staging.subscriptions` with type casting and basic audits
- **Models (TABLEs):**
  - `dim.dim_plans` — plan catalog with normalized numeric/timestamp fields
  - `fct.subscription_changes` — one row per plan change or cancellation, with `old_plan_id`, `new_plan_id`, `change_date`, and `change_type`
- **Orchestration:** Hourly runs for the dim and fact models via SQLMesh, executed by a PowerShell script with Windows Task Scheduler.
- **Quality checks:** Two unit tests (one upgrade, one cancel) and `not_null` audits in staging
- **Observability:** Hourly run logs at `C:\data_pipeline_summer_2025\sqlmesh_run.log`

### Business Impact

- **Visibility into plan movement:** Identify which plans customers upgrade to, downgrade from, and when cancellations occur.
- **Actionable trends:** Track upgrade/downgrade mix and churn patterns by day/week to inform pricing, packaging, and promos.
- **Plan performance insights:** Use `dim.dim_plans` attributes (price, limits, storage) to evaluate which features correlate with retention or churn.
- **Operational freshness:** Hourly updates enable timely reporting and faster feedback loops for the growth team.


### Next steps
1. **Incrementalize the fact**  
   Convert `fct.subscription_changes` to `INCREMENTAL_BY_TIME_RANGE` on `change_date` to process only new data each run.
2. **Tighten tests & audits**  
   Add uniqueness (one event per subscription per day), foreign-key checks to `dim.dim_plans`, and a simple freshness audit (max `change_date`).
3. **Add rollups / marts**  
   Create a daily summary table (e.g., `fct_subscription_changes_by_day`) with counts of upgrades, downgrades, and cancels for BI.
4. **Operational polish**  
   Keep hourly logs, enable “Run whether user is logged on or not,” and add a lightweight alert for failed runs or unexpected rowcount drops.
5. **Portability & CI**  
   Provide a one-command setup script and add CI to run `sqlmesh test` on pull requests.

**Wrap-up:** The pipeline addresses the core business question—plan changes and cancellations—on an hourly cadence with clear layers (raw → staging → dim/fact). It’s reliable on Windows and designed to scale with incrementalization and a few targeted extensions.