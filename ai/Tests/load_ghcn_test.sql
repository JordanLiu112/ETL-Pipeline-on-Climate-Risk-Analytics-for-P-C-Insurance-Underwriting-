-- Instant row counter to check idempotency 
SET ROLE comet_write;
SET search_path = comet, course, public;

SELECT reltuples::bigint AS estimated_row_count
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet'
  AND c.relname = 'ghcn_daily_5yrs';