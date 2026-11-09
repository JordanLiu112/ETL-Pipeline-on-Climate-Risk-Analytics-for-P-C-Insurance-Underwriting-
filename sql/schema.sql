-- Schema: creates every table, key, and constraint from scratch.
--
-- What goes here: one CREATE TABLE per table, in an order that works (referenced tables
-- first), each with a comment giving its row unit. Running this file on an empty team
-- schema must succeed. Replace the example with your own tables.
--
-- Run it as your team, so the tables belong to the team and survive the handoff:
--   SET ROLE dasher_write;
--   SET search_path = dasher, course, public;

-- Example: the shared course tables, as a team would write them.

-- Row unit: one weather station.

SET ROLE comet_write;
SET search_path = comet, course, public;


CREATE TABLE IF NOT EXISTS stations (
  station_id TEXT PRIMARY KEY,
  name       TEXT NOT NULL,
  state      CHAR(2) CHECK (state ~ '^[A-Z]{2}$'),
  lat        DOUBLE PRECISION NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lon        DOUBLE PRECISION NOT NULL CHECK (lon BETWEEN -180 AND 180),
  elevation  NUMERIC(7, 2)                       -- meters
);

-- Row unit: one station on one date.
CREATE TABLE IF NOT EXISTS observations (
  obs_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  station_id TEXT NOT NULL REFERENCES stations (station_id),
  date       DATE NOT NULL,
  tmax       NUMERIC,                            -- degrees C
  tmin       NUMERIC,                            -- degrees C
  precip     NUMERIC CHECK (precip >= 0),        -- millimeters
  CHECK (tmax IS NULL OR tmin IS NULL OR tmax >= tmin),
  UNIQUE (station_id, date)
);

-- Row unit: one run of src/refresh.py.
CREATE TABLE IF NOT EXISTS ingestion_runs (
  run_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  started_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  source        TEXT NOT NULL,
  rows_staged   INTEGER NOT NULL,
  rows_inserted INTEGER NOT NULL,
  rows_updated  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS pittsburgh_oct (
  station_id TEXT,
  date       DATE,
  tmax       NUMERIC,
  tmin       NUMERIC,
  precip     NUMERIC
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
    event_id BIGINT,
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
    event_id BIGINT,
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
