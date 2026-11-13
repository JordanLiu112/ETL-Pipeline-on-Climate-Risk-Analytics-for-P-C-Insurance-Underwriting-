Steps for refresh_zillow.py
1. PATH
Starts by identifying the exact path to the csv file containing Zillow data for all homes by county. Every month, the csv file needs to be updated with the latest version on the [Zillow website](https://www.zillow.com/research/data/). Make sure to go under Home Values, select the All Homes option as Data Type and County as Geography. Save the csv file to data/raw/Zillow/.

2. With connect
Starts the atomic transaction (below all the function definitions). If the refresh process fails halfway, all changes are rolled back, and the target table zillow_county_monthly is left unchanged. The refresh is all-or-nothing. Adding --dry-run to the command in the terminal executes every step, prints the counts, but rolls back all changes at the end with psycopg.Rollback() at the end so nothing commits. 

3. Fetch 
fetch() reads the Zillow CSV and filters the date column headers to [start, end) before reshaping the table. E.g. for --start 2025-09-01 --end 2025-10-01, it fetches 2025-09-30 but not 2025-10-01. It creates a 5-character FIPS code from the state code and municipal code, converts the month columns into a long-format table, drops rows with NULL Zillow values, and rounds Zillow values to 2 decimal places to reflect dollar-and-cent digits. 

4. Load staging table
load_stage() creates a temporary staging table stage_zillow_county_monthly, which Postgres will drop automatically after the transaction (ON COMMIT DROP). It uses COPY…FROM STDIN to stream values quickly into the table. This tells PostgreSQL to switch to bulk copy mode and drop the command parser, so that values are not entered into SQL text. 

5. Validate staged data
Run the queries defined in CHECKS against the staging table. One row unit should be the Zillow Home Value Index (ZHVI) for all homes in one county for one month. So the queries look for two rows with the same region ID and observation date, NULL or negative Zillow values, non-5-digit FIPS codes, state codes that are not two characters, and NULL (region_id, obs-date) keys. If any of the checks fail, the transaction aborts, and no changes are committed.

6. INSERT…ON CONFLICT…DO UPDATE
merge() counts existing rows in the target table and then runs INSERT…ON CONFLICT (region_id, obs_date) DO UPDATE, which inserts any new rows from the staging table and updates old rows with new values if they are different. It counts the number of rows that have been updated and the number of rows that have been inserted. 

7. Record the run (log_run)
log_run() inserts a row into the table ingestion_runs with the source name, rows staged, rows inserted, and rows updated. A failed run or --dry-run does not leave an entry behind, since all steps in the refresh process are executed in one transaction. 
