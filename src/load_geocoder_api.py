# Implementation of loader function to attach FIPS code to stations table using FCC API

from concurrent.futures import ThreadPoolExecutor, as_completed
import requests
from course_db import connect

TEAM = "comet"
CENSUS_GEOCODER_URL = "https://geocoding.geo.census.gov/geocoder/geographies/coordinates"
MAX_WORKERS = 20  # Keep thread pool moderate to comply with Census API limits


def resolve_station_fips(station):
    """Query U.S. Census Geocoder API for lat/lon geography."""
    station_id, lat, lon = station
    try:
        params = {
            "x": lon,  # Census API expects x = longitude
            "y": lat,  # Census API expects y = latitude
            "benchmark": "Public_AR_Current",
            "vintage": "Current_Current",
            "format": "json",
        }
        res = requests.get(CENSUS_GEOCODER_URL, params=params, timeout=10).json()

        counties = res.get("result", {}).get("geographies", {}).get("Counties", [])
        if counties:
            # GEOID is the combined 5-digit FIPS (e.g., '06037')
            fips = counties[0].get("GEOID")
            if not fips:
                fips = counties[0].get("STATE", "") + counties[0].get("COUNTY", "")

            if len(fips) == 5:
                return (fips, station_id)
    except Exception:
        pass
    return None


with connect(team=TEAM) as conn:
    with conn.cursor() as cur:
        cur.execute("SET search_path TO comet, public;")

        # 1. Ensure fips column exists
        cur.execute("ALTER TABLE comet.stations ADD COLUMN IF NOT EXISTS fips VARCHAR(5);")

        # 2. Fetch stations missing FIPS
        cur.execute(
            """
            SELECT station_id, lat, lon 
            FROM comet.stations 
            WHERE fips IS NULL AND lat IS NOT NULL AND lon IS NOT NULL;
        """
        )
        stations = cur.fetchall()
        total_stations = len(stations)
        print(
            f"Resolving FIPS for {total_stations:,} stations via Census Geocoder ({MAX_WORKERS} threads)..."
        )

        updates = []
        completed = 0

        # 3. Parallel API Execution
        with ThreadPoolExecutor(max_workers=MAX_WORKERS) as executor:
            futures = [executor.submit(resolve_station_fips, s) for s in stations]

            for future in as_completed(futures):
                result = future.result()
                if result:
                    updates.append(result)

                completed += 1
                if completed % 2500 == 0 or completed == total_stations:
                    print(f"  Progress: {completed:,} / {total_stations:,} stations queried...")

        # 4. Batch update PostgreSQL
        if updates:
            print(f"Updating {len(updates):,} station FIPS records in PostgreSQL...")
            cur.executemany("UPDATE comet.stations SET fips = %s WHERE station_id = %s;", updates)
            print("SUCCESS: Station FIPS mapping complete via Census Geocoder.")
        else:
            print("No stations were updated.")