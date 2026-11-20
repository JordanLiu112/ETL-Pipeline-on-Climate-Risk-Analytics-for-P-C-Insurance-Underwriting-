-- Question:   How does severe weather exposure (e.g., hail) vary by season across targeted regions, 
--             and what are the implications for seasonal asset pricing?
-- Client use: for property claims workforce planning and seasonal rates adjustment
-- Row unit:   one station on one day with all meteorological measurements (wide table)
-- Excludes:   M-, Q-, and S-flags, observation times, non-target elements (e.g. sand), non-target stations (e.g. volunteer rain gauges)
-- Test:       sql/tests/t02_load_ghcn.sql
--
-- Reading the result:
--   * This ETL script creates the partitioned table comet.ghcn_daily_wide (2021–2026) and does not
--     return a result set; downstream queries read from this table.
--   * Only seven elements are pivoted: TMAX, TMIN, PRCP, SNOW, WT03 (thunder), WT05 (hail), and WSF5 (peak 5-sec wind).
--   * Units remain in raw GHCN tenths/millimeters (e.g., TMAX/TMIN in tenths of °C, PRCP in tenths of mm, WSF5 in tenths of m/s).
--   * 2026 contains partial-year data, and ghcn_daily_5yrs is truncated at the end of the transaction to free space.


-- Implementation of wide table for GHCN daily meteorological data at USW and USC stations (2021-2026)
-- Raw GHCN daily meteorological data is stored in a long table (ghcn_daily_5yrs) with ~50 million rows
-- a wide table drops 75% of the rows and is much easier to query, but takes ~10 minutes to create

BEGIN;

SET ROLE comet_write;
SET search_path TO comet, course, public;

-- allocate extra session memory 
SET work_mem = '1GB';
SET maintenance_work_mem = '1GB';

-- Drop and recreate table to clear out possible bad data and load fresh data 
-- Need to drop keys temporarily to speed up the INSERT process
DROP TABLE IF EXISTS ghcn_daily_wide;

CREATE TABLE IF NOT EXISTS ghcn_daily_wide (
    station_id VARCHAR(11) NOT NULL,
    obs_date DATE NOT NULL,
    tmax INTEGER,
    tmin INTEGER,
    prcp INTEGER,
    snow INTEGER,
    wt03 INTEGER,
    wt05 INTEGER,
    wsf5 INTEGER
) PARTITION BY RANGE (obs_date);

-- Create partitions by year
CREATE TABLE ghcn_daily_wide_2021 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2021-01-01') TO ('2022-01-01');

CREATE TABLE ghcn_daily_wide_2022 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2022-01-01') TO ('2023-01-01');

CREATE TABLE ghcn_daily_wide_2023 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2023-01-01') TO ('2024-01-01');

CREATE TABLE ghcn_daily_wide_2024 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

CREATE TABLE ghcn_daily_wide_2025 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2025-01-01') TO ('2026-01-01');

CREATE TABLE ghcn_daily_wide_2026 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');

-- Row unit: daily weather measurements of multiple meteorological variables at one station on one day
-- INSERTs need to be broken up or it will time out
-- 2021
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2021-01-01' AND obs_date < '2022-01-01'
GROUP BY station_id, obs_date;

-- 2022
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2022-01-01' AND obs_date < '2023-01-01'
GROUP BY station_id, obs_date;

-- 2023
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2023-01-01' AND obs_date < '2024-01-01'
GROUP BY station_id, obs_date;

-- 2024
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2024-01-01' AND obs_date < '2025-01-01'
GROUP BY station_id, obs_date;

-- 2025
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2025-01-01' AND obs_date < '2026-01-01'
GROUP BY station_id, obs_date;

-- 2026 (partial year)
INSERT INTO ghcn_daily_wide
SELECT 
    station_id, obs_date,
    MAX(CASE WHEN element = 'TMAX' THEN value END),
    MAX(CASE WHEN element = 'TMIN' THEN value END),
    MAX(CASE WHEN element = 'PRCP' THEN value END),
    MAX(CASE WHEN element = 'SNOW' THEN value END),
    MAX(CASE WHEN element = 'WT03' THEN value END),
    MAX(CASE WHEN element = 'WT05' THEN value END),
    MAX(CASE WHEN element = 'WSF5' THEN value END)
FROM ghcn_daily_5yrs
WHERE obs_date >= '2026-01-01'
GROUP BY station_id, obs_date;

-- Free up space by truncating raw GHCN daily table after creating wide table
TRUNCATE TABLE ghcn_daily_5yrs; 

-- Add primary key on (station_id, obs_date) after the INSERTs for speed
ALTER TABLE ghcn_daily_wide ADD PRIMARY KEY (station_id, obs_date);

-- Create index to increase query speed
CREATE INDEX idx_ghcn_wide_obs_date
    ON ghcn_daily_wide (obs_date);

-- Add foreign key constraint to ghcn_daily_wide referencing stations table
ALTER TABLE ghcn_daily_wide
ADD CONSTRAINT fk_ghcn_wide_station
FOREIGN KEY (station_id) 
REFERENCES stations(station_id);

COMMIT;


