-- Schema: creates every table, key, and constraint from scratch.
--
-- What goes here: one CREATE TABLE per table, in an order that works (referenced tables
-- first), each with a comment giving its row unit. Running this file on an empty team
-- schema must succeed. Replace the example with your own tables.
--
-- Run it as your team, so the tables belong to the team and survive the handoff:
--   SET ROLE dasher_write;
--   SET search_path = dasher, course, public;


SET ROLE comet_write;
SET search_path = comet, course, public;

-- Row unit: one US NWS or Co-op weather station with its metadata, like longitude, latitude, and county FIPS
CREATE TABLE IF NOT EXISTS stations (
  station_id TEXT PRIMARY KEY,
  name       TEXT NOT NULL,
  state      CHAR(2) CHECK (state ~ '^[A-Z]{2}$'),
  fips       VARCHAR(5) CHECK (fips ~ '^[0-9]{5}$'),
  lat        DOUBLE PRECISION NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lon        DOUBLE PRECISION NOT NULL CHECK (lon BETWEEN -180 AND 180),
  elevation  NUMERIC(7, 2)                       -- meters
);
CREATE INDEX IF NOT EXISTS idx_stations_fips ON stations (fips);
-- 24,730 rows

-- Row unit: one station and one meteorological variable, with the years of data available for that variable at that station
CREATE TABLE IF NOT EXISTS ghcn_inventory (
  station_id TEXT NOT NULL,
  lat        DOUBLE PRECISION NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lon        DOUBLE PRECISION NOT NULL CHECK (lon BETWEEN -180 AND 180),
  element    TEXT NOT NULL,
  first_year INTEGER CHECK (first_year >= 1750),
  last_year  INTEGER CHECK (last_year >= 1750),
  PRIMARY KEY (station_id, element),
  CHECK (last_year >= first_year),
  FOREIGN KEY (station_id) REFERENCES stations(station_id)
);
-- 327,629 rows

-- Row unit: one run of src/refresh.py.
CREATE TABLE IF NOT EXISTS ingestion_runs (
  run_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  started_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  source        TEXT NOT NULL,
  rows_staged   INTEGER NOT NULL,
  rows_inserted INTEGER NOT NULL,
  rows_updated  INTEGER NOT NULL
);

-- Event details data from the NOAA Storm Events Database, 1950-2026. Row unit: one storm event.
CREATE TABLE IF NOT EXISTS storm_details_60yr (
    begin_yearmonth INTEGER,
    begin_day INTEGER,
    begin_time TEXT,
    end_yearmonth INTEGER,
    end_day INTEGER,
    end_time TEXT,
    episode_id BIGINT,
    event_id BIGINT PRIMARY KEY,
    state TEXT,
    state_fips TEXT,
    year INTEGER,
    month_name TEXT,
    event_type TEXT,
    cz_type TEXT,
    cz_fips TEXT,
    cz_name TEXT,
    wfo TEXT,
    begin_date_time TEXT,
    cz_timezone TEXT,
    end_date_time TEXT,
    injuries_direct INTEGER,
    injuries_indirect INTEGER,
    deaths_direct INTEGER,
    deaths_indirect INTEGER,
    damage_property TEXT,
    damage_crops TEXT,
    source TEXT,
    magnitude TEXT,
    magnitude_type TEXT,
    flood_cause TEXT,
    category TEXT,
    tor_f_scale TEXT,
    tor_length TEXT,
    tor_width TEXT,
    tor_other_wfo TEXT,
    tor_other_cz_state TEXT,
    tor_other_cz_fips TEXT,
    tor_other_cz_name TEXT,
    begin_range TEXT,
    begin_azimuth TEXT,
    begin_location TEXT,
    end_range TEXT,
    end_azimuth TEXT,
    end_location TEXT,
    begin_lat DOUBLE PRECISION,
    begin_lon DOUBLE PRECISION,
    end_lat DOUBLE PRECISION,
    end_lon DOUBLE PRECISION,
    episode_narrative TEXT,
    event_narrative TEXT,
    data_source TEXT
);

-- Event details data from the NOAA Storm Events Database, 2015-2025. Row unit: one storm event.
CREATE TABLE IF NOT EXISTS storm_details_10yr (
    LIKE storm_details_60yr INCLUDING ALL
);

-- Event fatality data from the NOAA Storm Events Database, 2015-2025. Row unit: one fatality.
CREATE TABLE IF NOT EXISTS storm_fatalities_10yr (
    fat_yearmonth INTEGER,
    fat_day INTEGER,
    fat_time TEXT,
    fatality_id BIGINT PRIMARY KEY,
    event_id BIGINT NOT NULL REFERENCES storm_details_10yr(event_id),
    fatality_type TEXT,
    fatality_date TEXT,
    fatality_age INTEGER,
    fatality_sex TEXT,
    fatality_location TEXT,
    event_yearmonth INTEGER
);

-- Event location data from the NOAA Storm Events Database, 2015-2025. Row unit: one event location.
CREATE TABLE IF NOT EXISTS storm_locations_10yr (
    yearmonth INTEGER,
    episode_id BIGINT,
    event_id BIGINT NOT NULL REFERENCES storm_details_10yr(event_id),
    location_index INTEGER,
    "range" NUMERIC,
    azimuth TEXT,
    location TEXT,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    lat2 TEXT,
    lon2 TEXT,
    PRIMARY KEY (event_id, location_index)
);

-- Row unit: one daily weather measurement of one meteorological variable at one station on one day.
CREATE TABLE IF NOT EXISTS ghcn_daily_5yrs (
    station_id VARCHAR(11) NOT NULL,
    obs_date DATE NOT NULL,
    element VARCHAR(4) NOT NULL,
    value INTEGER NOT NULL,
    m_flag VARCHAR(1),
    q_flag VARCHAR(1) CHECK (q_flag IS NULL),
    s_flag VARCHAR(1),
    obs_time VARCHAR(4),
    PRIMARY KEY (station_id, obs_date, element)
);
-- Primary key is dropped during initial raw data loading (~50M rows) for speed and rebuilt immediately afterwards
-- station_id is not a foreign key here to speed up the initial load, but gets added as a foreign key to the transformed wide table later.
-- sql/q02-extreme-weather-variance/01_transform_ghcn_wide.sql transforms ghcn_daily_5yrs into a wide table (~14M rows) and truncates the long table

-- Row unit: Zillow Home Value Index (ZHVI) for all homes in one county for one month (long format)
CREATE TABLE IF NOT EXISTS zillow_county_monthly (
    region_id       INTEGER NOT NULL,
    fips            VARCHAR(5) NOT NULL, -- 5-digit State + Muni FIPS code (e.g. '06037')
    region_name     TEXT NOT NULL,       -- e.g. 'Los Angeles County'
    state           CHAR(2) NOT NULL,    -- e.g. 'CA'
    metro           TEXT,                -- e.g. 'Los Angeles-Long Beach-Anaheim, CA'
    size_rank       INTEGER,
    obs_date        DATE NOT NULL,       -- Last day of the month
    zhvi            NUMERIC(12, 2),      -- Zillow Home Value Index ($)
    PRIMARY KEY (region_id, obs_date)
);
-- 211,160 rows

-- Row unit: US Census Bureau annual population estimate for one county for one year (long format)
CREATE TABLE IF NOT EXISTS county_population (
    fips        VARCHAR(5) NOT NULL,
    obs_year    INTEGER NOT NULL,
    state_name  TEXT NOT NULL,
    county_name TEXT NOT NULL,
    population  INTEGER NOT NULL,
    PRIMARY KEY (fips, obs_year)
);
-- 15720 rows

-- ---------------------------------------------------------------------------------------
-- Tables for q02 (extreme weather variance & seasonal exposure)
-- ---------------------------------------------------------------------------------------

-- Row unit: one station on one day with all meteorological measurements (wide table, 2021-2026).
CREATE TABLE IF NOT EXISTS ghcn_daily_wide (
    station_id VARCHAR(11) NOT NULL,
    obs_date   DATE NOT NULL,
    tmax       INTEGER,
    tmin       INTEGER,
    prcp       INTEGER CHECK (prcp IS NULL OR prcp >= 0),
    snow       INTEGER CHECK (snow IS NULL OR snow >= 0),
    wt03       INTEGER,
    wt05       INTEGER,
    wsf5       INTEGER CHECK (wsf5 IS NULL OR wsf5 >= 0),
    CHECK (tmax IS NULL OR tmin IS NULL OR tmax >= tmin),
    PRIMARY KEY (station_id, obs_date),
    CONSTRAINT fk_ghcn_wide_station
        FOREIGN KEY (station_id)
        REFERENCES stations(station_id)
) PARTITION BY RANGE (obs_date);

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2021 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2021-01-01') TO ('2022-01-01');

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2022 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2022-01-01') TO ('2023-01-01');

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2023 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2023-01-01') TO ('2024-01-01');

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2024 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2025 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2025-01-01') TO ('2026-01-01');

CREATE TABLE IF NOT EXISTS ghcn_daily_wide_2026 PARTITION OF ghcn_daily_wide
    FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');

CREATE INDEX IF NOT EXISTS idx_ghcn_wide_obs_date
    ON ghcn_daily_wide (obs_date);

-- Row unit: all types of severe weather exposure to people and property in one state in one season of one year (2021-2025).
CREATE TABLE IF NOT EXISTS state_seasonal_weather_exposure (
    state_name             TEXT NOT NULL,
    obs_year               INTEGER NOT NULL CHECK (obs_year BETWEEN 2021 AND 2026),
    season                 TEXT NOT NULL CHECK (season IN ('1_Winter', '2_Spring', '3_Summer', '4_Fall')),
    total_state_population BIGINT CHECK (total_state_population > 0),
    hail_person_days       NUMERIC,
    thunder_person_days    NUMERIC,
    wind_person_days       NUMERIC,
    rain_person_days       NUMERIC,
    snow_person_days       NUMERIC,
    total_person_days      NUMERIC,
    hail_dollar_days       NUMERIC,
    thunder_dollar_days    NUMERIC,
    wind_dollar_days       NUMERIC,
    rain_dollar_days       NUMERIC,
    snow_dollar_days       NUMERIC,
    total_dollar_days      NUMERIC,
    PRIMARY KEY (state_name, obs_year, season)
);

-- ---------------------------------------------------------------------------------------
-- Tables for q04 (storm damage against fatalities, per capita)
-- ---------------------------------------------------------------------------------------

-- Row unit: one county in one ACS 5-year release (acs_year is the last year of the
-- five-year period, e.g. 2024 = 2020-2024). Loaded by src/load_acs.py.
CREATE TABLE IF NOT EXISTS acs_county (
    fips                  VARCHAR(5) NOT NULL CHECK (fips ~ '^[0-9]{5}$'),
    acs_year              INTEGER NOT NULL CHECK (acs_year >= 2009),
    population            INTEGER NOT NULL CHECK (population >= 0),   -- B01003_001
    population_moe        INTEGER,                                     -- NULL when Census publishes none
    median_home_value     INTEGER CHECK (median_home_value > 0),       -- B25077_001, dollars; NULL when suppressed
    median_home_value_moe INTEGER,
    PRIMARY KEY (fips, acs_year)
);
-- about 3,220 rows per year

-- Row unit: one NWS public forecast zone and one county it covers, in one version of the
-- zone-county file. A zone can cover several counties, and a county several zones. Used
-- to place Storm Events recorded by zone (cz_type = 'Z') in counties: match each event to
-- the newest vintage on or before its date (the oldest vintage for earlier events).
-- Loaded by src/load_nws_zones.py.
CREATE TABLE IF NOT EXISTS nws_zone_county (
    vintage     DATE NOT NULL,            -- date the file took effect, e.g. 2026-04-16
    state_abbr  CHAR(2) NOT NULL,
    state_fips  CHAR(2) NOT NULL CHECK (state_fips ~ '^[0-9]{2}$'),  -- the ZONE's state, which can differ from the county's
    zone        INTEGER NOT NULL CHECK (zone BETWEEN 0 AND 999),
    zone_name   TEXT NOT NULL,
    cwa         TEXT,                     -- NWS office responsible for the zone
    fips        VARCHAR(5) NOT NULL CHECK (fips ~ '^[0-9]{5}$'),
    county_name TEXT NOT NULL,
    PRIMARY KEY (vintage, state_fips, zone, fips)
);
-- about 4,850 rows per vintage; 7 vintages (March 2022 to April 2026)