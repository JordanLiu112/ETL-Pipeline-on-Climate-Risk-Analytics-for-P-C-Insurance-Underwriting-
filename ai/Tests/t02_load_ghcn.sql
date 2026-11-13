SET ROLE comet_write;
SET search_path = comet, course, public;

SELECT reltuples::bigint AS estimated_row_count
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'comet'
  AND c.relname = 'ghcn_daily_5yrs';
-- Result after running the loader twice in a row: 47,502,704 
-- Result after truncating the table after the long-to-wide conversion: -1