MODEL (
  name staging.plans,
  kind VIEW,
  audits (
    not_null(columns := (plan_id))
  )
);

SELECT 
    plan_id,
    plan_name,
    plan_level,
    price,
    max_hikes_per_month,
    photo_storage_gb,
    description,
    created_at
FROM raw.plans