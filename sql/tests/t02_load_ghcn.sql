-- Test for comet.ghcn_daily_5yrs: verify estimated row count is either populated (~47.5M rows
-- after raw load) or truncated (-1 / 0 after long-to-wide conversion).
-- Passes when it returns zero rows. Any row returned indicates an unexpected table state.

SET ROLE comet_write;
SET search_path = comet, course, public;

SELECT
    c.relname AS table_name,
    c.reltuples::bigint AS estimated_row_count
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet'
  AND c.relname = 'ghcn_daily_5yrs'
  AND c.reltuples::bigint NOT IN (-1, 0)
  AND c.reltuples::bigint < 40000000;