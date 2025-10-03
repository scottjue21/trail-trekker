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

- **Materialization:**  Staging models are **VIEWS**; `dim.dim_plans` and `fct.subscription_changes` are **TABLES**.

- **Type handling:**  CSV inputs can be messy, so staging uses `TRY_CAST` to coerce numbers/dates without failing runs.

- **Scheduling scope:**  Only **materialized tables** receive cron schedules; staging views remain **unscheduled**.


## Solution and Next Steps

**Summary:** This project loads Trail Trekker CSVs into DuckDB, standardizes them in staging views, and models a dimension and a fact table. The result is hourly visibility into plan changes and churn using a clear layered design (raw → staging → dim/fact). It is scheduled with SQLMesh + Task Scheduler and can scale with incremental loads and automated checks.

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
   Convert `fct.subscription_changes` to `INCREMENTAL_BY_TIME_RANGE` on `change_date` so each run processes only new data.

2. **Strengthen quality checks**  
   Add uniqueness (one event per subscription per day), FK checks to `dim.dim_plans`, and a simple freshness audit.

3. **Add summaries for BI**  
   Build daily rollups (e.g., `fct_subscription_changes_by_day`) with counts of upgrades, downgrades, and cancels.

4. **Operational + Continuous Integration improvements**  
   Add lightweight failure alerts for scheduled runs so issues are caught immediately.  
   Run `sqlmesh test` on every pull request so changes are validated before being merged.

## Who am I?

Hi, I’m Scott. I’m a data professional with 13+ years of experience turning complex, fragmented data into clear, decision-ready insights. With an MS in Data Science and a background in FP&A, I blend business context with analytics engineering to build scalable workflows, automate reporting, and improve data quality. I’m passionate about continuous learning and regularly build personal projects to deepen my skill set. I’m currently seeking new opportunities to tackle complex challenges and make an impact. I enjoy delivering solutions that are technically sound, strategically aligned, and genuinely useful—especially across analytics & data modeling, automation/ETL, and data quality/testing.

**Let’s connect!** → **LinkedIn:** https://www.linkedin.com/in/scottjue

