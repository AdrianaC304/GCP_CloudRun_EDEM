-- ------------------------------------------------------------------
-- TODO (Challenge 2): complete this query.
--
-- For each order_date, country and product, calculate:
--   orders   -> number of different orders     (hint: COUNT(DISTINCT ...))
--   units    -> total quantity sold            (hint: SUM(...))
--   revenue  -> quantity * unit_price, summed and rounded to 2 decimals
--
-- Each task must only process ITS countries. Keep this filter as it is:
--   country IN UNNEST(@countries)
-- @countries is the list of countries of this task, chosen in main.py.
--
-- The tables have no dataset in front: the job reads them from YOUR
-- dataset (the DATASET env var, lab_<your name>).
--
-- You can test the SELECT part in the BigQuery console first
-- (replace the filter with country IN ('DE', 'PT'), for example, and write your
-- dataset in front of the table: FROM `lab_<your name>.orders_raw`).
-- ------------------------------------------------------------------
INSERT INTO `daily_kpis`
  (execution, computed_at, order_date, country, product, orders, units, revenue)
SELECT
  @execution,
  CURRENT_TIMESTAMP(),
  order_date,
  country,
  product,
  0 AS orders,    -- TODO: number of different orders
  0 AS units,     -- TODO: total units sold
  0 AS revenue    -- TODO: quantity x price, summed, 2 decimals
FROM `orders_raw`
WHERE country IN UNNEST(@countries)  -- only the countries of this task
GROUP BY order_date, country, product
