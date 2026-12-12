-- GA4 e-commerce analysis: Google Merchandise Store (obfuscated sample, Nov 2020 - Jan 2021)
-- Source: bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*
-- One query, long format output (tbl + keys + values) for the dashboard.
-- Author: Mykhailo Revunov

WITH ev AS (
  SELECT
    PARSE_DATE('%Y%m%d', event_date)                                             AS d,
    user_pseudo_id                                                               AS u,
    event_name                                                                   AS e,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'ga_session_id') AS sid,
    device.category                                                              AS dev,
    geo.country                                                                  AS country,
    CONCAT(traffic_source.source, ' / ', traffic_source.medium)                  AS channel,
    traffic_source.medium                                                        AS medium,
    ecommerce.purchase_revenue_in_usd                                            AS rev,
    ecommerce.transaction_id                                                     AS tid
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
),

-- 1. Headline KPIs
kpi AS (
  SELECT 'kpi' AS tbl, 'total' AS k1, '' AS k2,
    COUNT(DISTINCT u)                                        AS v1,  -- users
    COUNT(DISTINCT CONCAT(u, CAST(sid AS STRING)))           AS v2,  -- sessions
    COUNT(DISTINCT IF(e = 'purchase', u, NULL))              AS v3,  -- purchasers
    COUNT(DISTINCT IF(e = 'purchase', tid, NULL))            AS v4,  -- orders
    SUM(IF(e = 'purchase', rev, 0))                          AS v5   -- revenue, USD
  FROM ev
),

-- 2. Daily trend
daily AS (
  SELECT 'daily', CAST(d AS STRING), '',
    COUNT(DISTINCT u),
    COUNT(DISTINCT CONCAT(u, CAST(sid AS STRING))),
    COUNT(DISTINCT IF(e = 'purchase', u, NULL)),
    COUNT(DISTINCT IF(e = 'purchase', tid, NULL)),
    SUM(IF(e = 'purchase', rev, 0))
  FROM ev GROUP BY d
),

-- 3. Purchase funnel: users who reached each step (overall and by device)
steps AS (
  SELECT * FROM UNNEST([
    STRUCT(1 AS n, 'page_view' AS e), (2, 'view_item'), (3, 'add_to_cart'),
    (4, 'begin_checkout'), (5, 'add_shipping_info'), (6, 'add_payment_info'), (7, 'purchase')])
),
funnel AS (
  SELECT 'funnel', s.e, x.dev, COUNT(DISTINCT x.u), s.n, NULL, NULL, NULL
  FROM steps s
  JOIN (SELECT u, e, dev FROM ev UNION ALL SELECT u, e, 'All' FROM ev) x USING (e)
  GROUP BY s.e, x.dev, s.n
),

-- 4. Acquisition channels (user first-touch source / medium)
channels AS (
  SELECT 'channel', channel, medium,
    COUNT(DISTINCT u),
    COUNT(DISTINCT CONCAT(u, CAST(sid AS STRING))),
    COUNT(DISTINCT IF(e = 'purchase', u, NULL)),
    COUNT(DISTINCT IF(e = 'purchase', tid, NULL)),
    SUM(IF(e = 'purchase', rev, 0))
  FROM ev GROUP BY channel, medium
),

-- 5. Devices
devices AS (
  SELECT 'device', dev, '',
    COUNT(DISTINCT u),
    COUNT(DISTINCT CONCAT(u, CAST(sid AS STRING))),
    COUNT(DISTINCT IF(e = 'purchase', u, NULL)),
    COUNT(DISTINCT IF(e = 'purchase', tid, NULL)),
    SUM(IF(e = 'purchase', rev, 0))
  FROM ev GROUP BY dev
),

-- 6. Countries
countries AS (
  SELECT 'country', country, '',
    COUNT(DISTINCT u),
    COUNT(DISTINCT CONCAT(u, CAST(sid AS STRING))),
    COUNT(DISTINCT IF(e = 'purchase', u, NULL)),
    COUNT(DISTINCT IF(e = 'purchase', tid, NULL)),
    SUM(IF(e = 'purchase', rev, 0))
  FROM ev GROUP BY country
),

-- 7. Weekly retention cohorts (cohort = week of first activity)
first_week AS (
  SELECT u, DATE_TRUNC(MIN(d), WEEK(MONDAY)) AS cw FROM ev GROUP BY u
),
cohorts AS (
  SELECT 'cohort', CAST(f.cw AS STRING),
    CAST(DATE_DIFF(DATE_TRUNC(a.d, WEEK(MONDAY)), f.cw, WEEK(MONDAY)) AS STRING),
    COUNT(DISTINCT a.u), NULL, NULL, NULL, NULL
  FROM (SELECT DISTINCT u, d FROM ev) a JOIN first_week f USING (u)
  GROUP BY 2, 3
),

-- 8. Products (purchased items)
products AS (
  SELECT 'product', i.item_name, i.item_category,
    SUM(i.quantity), COUNT(DISTINCT ecommerce.transaction_id), NULL, NULL,
    SUM(i.item_revenue_in_usd)
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`, UNNEST(items) i
  WHERE event_name = 'purchase'
  GROUP BY 2, 3
)

SELECT * FROM kpi
UNION ALL SELECT * FROM daily
UNION ALL SELECT * FROM funnel
UNION ALL SELECT * FROM channels
UNION ALL SELECT * FROM devices
UNION ALL SELECT * FROM countries
UNION ALL SELECT * FROM cohorts
UNION ALL SELECT * FROM products
ORDER BY tbl, k1, k2
