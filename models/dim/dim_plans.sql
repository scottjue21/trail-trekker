MODEL (
  name dim.dim_plans,
  kind FULL,  -- small table; simplest to rebuild
  cron '@hourly',
  description 'Plan dimension with core attributes from staging.plans',
  audits (
    not_null(columns := (plan_id))
  ),
  column_descriptions (
    plan_id               = 'Unique plan identifier',
    plan_name             = 'Display name of plan',
    plan_level            = 'Tier or level of the plan',
    price                 = 'Price (numeric)',
    max_hikes_per_month   = 'Maximum of hikes allowed per month',
    photo_storage_gb      = 'Photo storage allocation (GB)',
    description           = 'Plan description',
    plan_created_at       = 'Plan creation timestamp (UTC if available)'
  )
);

SELECT
  plan_id,
  plan_name,
  plan_level,
  TRY_CAST(price AS DOUBLE)               AS price,
  TRY_CAST(max_hikes_per_month AS BIGINT) AS max_hikes_per_month,
  TRY_CAST(photo_storage_gb   AS BIGINT)  AS photo_storage_gb,
  description,
  TRY_CAST(created_at AS TIMESTAMP)       AS plan_created_at
FROM staging.plans;