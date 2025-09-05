MODEL (
  name staging.subscriptions,
  kind VIEW,
  audits ( not_null(columns := (subscription_id)) 
  )
);

SELECT
    subscription_id,
    customer_id,
    plan_id,
    billing_cycle,
    subscription_start_date,
    subscription_end_date,
    status,
    next_billing_date,payment_method
FROM raw.subscriptions;