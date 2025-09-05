MODEL (
  name fct.subscription_changes,
  cron '@hourly',
  kind FULL,

  description '
    Event-grain fact capturing subscription plan changes and cancellations only.
    Grain: one row per (customer_id, subscription_id, change_date).
    Excludes first-time starts. Classifies plan changes as upgrade/downgrade when price changes.
    Built from staging.subscriptions and staged plan prices.',
  audits (
    not_null(columns := (customer_id, subscription_id, change_date))
  ),
  column_descriptions (
    subscription_id   = 'Operational subscription ID for this event',
    customer_id       = 'Customer owning the subscription',
    old_plan_id       = 'Plan before the event',
    new_plan_id       = 'Plan after the event (NULL for cancellation)',
    change_type       = 'plan_change | upgrade | downgrade | cancel',
    change_date       = 'Effective date of the event',
    billing_cycle     = 'Billing cadence at the time of the event (e.g., monthly, annual)',
    next_billing_date = 'Next scheduled billing date at the time of the event (if any)',
    payment_method    = 'Payment method recorded at the time of the event'
  )
);

/* -----------------------------------------------------------------------------
   STEP 1: Normalize source and cast date-like fields to DATE for safe ordering.
   We carry subscription attributes forward so each emitted event has context.
----------------------------------------------------------------------------- */
WITH subs AS (
  SELECT
    subscription_id,
    customer_id,
    plan_id,
    billing_cycle,
    CAST(subscription_start_date AS DATE) AS start_date,
    CAST(subscription_end_date   AS DATE) AS end_date,
    status,
    CAST(next_billing_date AS DATE)       AS next_billing_date,
    payment_method
  FROM staging.subscriptions
),

/* -----------------------------------------------------------------------------
   STEP 2: Order the timeline within each (customer_id, subscription_id).
   LEAD() lets us look at the "next segment" to detect changes & boundaries.
----------------------------------------------------------------------------- */
ordered AS (
  SELECT
    s.*,
    LEAD(plan_id)    OVER (PARTITION BY customer_id, subscription_id ORDER BY start_date) AS next_plan_id,
    LEAD(start_date) OVER (PARTITION BY customer_id, subscription_id ORDER BY start_date) AS next_start_date
  FROM subs s
),

/* -----------------------------------------------------------------------------
   STEP 3: Pull in plan prices so we can classify plan changes as upgrades or
           downgrades based on price deltas (old vs new).
----------------------------------------------------------------------------- */
prices AS (
  SELECT
    plan_id,
    CAST(price AS DOUBLE) AS price
  FROM staging.plans
),

/* -----------------------------------------------------------------------------
   STEP 4: Identify PLAN CHANGE events.
     - A plan change occurs when the NEXT segment exists and next_plan_id != plan_id.
     - Event time is the NEXT segment's start (boundary between old and new).
     - We join the "next" row back to carry the post-change attributes
       (billing_cycle, next_billing_date, payment_method) as the state *after* change.
----------------------------------------------------------------------------- */
plan_changes AS (
  SELECT
    o.subscription_id,
    o.customer_id,
    o.plan_id          AS old_plan_id,
    o.next_plan_id     AS new_plan_id,
    o.next_start_date  AS change_date,
    -- attributes after the change (from the next segment)
    n.billing_cycle,
    n.next_billing_date,
    n.payment_method,
    -- prices for classification
    p_old.price AS old_price,
    p_new.price AS new_price
  FROM ordered o
  JOIN ordered n
    ON n.customer_id = o.customer_id
   AND n.subscription_id = o.subscription_id
   AND n.start_date = o.next_start_date
  LEFT JOIN prices p_old ON p_old.plan_id = o.plan_id
  LEFT JOIN prices p_new ON p_new.plan_id = o.next_plan_id
  WHERE o.next_plan_id IS NOT NULL
    AND o.next_plan_id <> o.plan_id
),

/* -----------------------------------------------------------------------------
   STEP 5: Classify each plan change:
     - upgrade   if new_price > old_price
     - downgrade if new_price < old_price
     - plan_change when prices are equal or missing
----------------------------------------------------------------------------- */
classified_changes AS (
  SELECT
    subscription_id,
    customer_id,
    old_plan_id,
    new_plan_id,
    change_date,
    CASE
      WHEN old_price IS NOT NULL AND new_price IS NOT NULL THEN
        CASE
          WHEN new_price > old_price THEN 'upgrade'
          WHEN new_price < old_price THEN 'downgrade'
          ELSE 'plan_change'
        END
      ELSE 'plan_change'
    END AS change_type,
    billing_cycle,
    next_billing_date,
    payment_method
  FROM plan_changes
),

/* -----------------------------------------------------------------------------
   STEP 6: Identify CANCELLATION events.
     - A cancel occurs when a segment has an end_date and there is NO following
       segment (i.e., next_start_date IS NULL) for this subscription_id.
     - We emit the event at the segment's end_date; new_plan_id is NULL.
----------------------------------------------------------------------------- */
cancels AS (
  SELECT
    o.subscription_id,
    o.customer_id,
    o.plan_id      AS old_plan_id,
    NULL           AS new_plan_id,
    o.end_date     AS change_date,
    'cancel'       AS change_type,
    o.billing_cycle,
    o.next_billing_date,
    o.payment_method
  FROM ordered o
  WHERE o.end_date IS NOT NULL
    AND o.next_start_date IS NULL
)

/* -----------------------------------------------------------------------------
   STEP 7: Create the final fact table rows.
   - Only classified plan changes and cancellations are included.
   - Starts are excluded by construction (no row where prev -> first).
----------------------------------------------------------------------------- */
SELECT * FROM classified_changes
UNION ALL
SELECT * FROM cancels;