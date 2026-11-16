------------------------------------------------------------------------

editor_options: markdown: wrap: 72 ---

# AI log

> **What goes here:** one table row for each substantial piece of AI-assisted work, newest first, and one short paragraph for each AI extension. Save prompts in `ai/prompts/` and link them. A check counts only if its evidence is linked; check numbers refer to the [AI verification checklist](https://stat.cmu.edu/~sgallagh/courses/mads-fall-2026/computing-36614/ai-verification-checklist.html). Receivers add their rows here too. Replace the example.

## Entries

| Date | Phase | Piece | Tool | Prompt | Kept, changed, or rejected | Checks and evidence |
|-----------|-----------|-----------|-----------|-----------|-----------|-----------|
| 2026-11-04 *(example)* | building | Merge statement in `src/refresh.py` | *assistant and version* | [prompt](prompts/2026-11-04-merge.txt) | Kept the `ON CONFLICT` merge; added `IS DISTINCT FROM` so an identical rerun doesn't rewrite every row | 4: [PostgreSQL `ON CONFLICT`](https://www.postgresql.org/docs/current/sql-insert.html#SQL-ON-CONFLICT); 7: `sql/tests/t02-rerun-changes-nothing.sql` |
| 2026-11-10 | building | FIPS code matching in `src\load_geocoder_api.py` | Google Gemini 3.6 | [ai/prompts/p02_geocoder_api.txt](ai/prompts/p02_geocoder_api.txt) | Kept most of it as it is after checking it over, performing a number of tests, and finding no issues. | 7: [sql\\tests\\t02_geocoder_api.sql](sql\tests\t02_geocoder_api.sql) |
| 2026-11-11 | building | Loader function for GHCN daily data | Google Gemini 3.6 | [ai/prompts/p02_load_ghcn_prompt.txt](ai/prompts/p02_load_ghcn.txt) | Kept the CSV path definitions, COPY…FROM STDIN, copy.write(); added filters for target elements and target station types at top of file, added progress indicators (‘Loaded x rows…’), added TRUNCATE idempotency safety, put all code under ‘with connect’ statement; discarded temp staging table and INSERT…ON CONFLICT which slowed down huge load | 1: 50M rows loaded into target table, as expected; 2; 3: `ai/Steps/s02_load_ghcn.sql`; 7: 47,502,704 rows after running load twice, -1 after truncating, see `sql/tests/t02_load_ghcn.sql`. |
| 2026-11-11 | building | `src/refresh_noaa.py` | ChatGPT (GPT-6) | [prompt](prompts/noaa_refresh.txt) | Used an AI-generated starting point based on the provided `refresh.py` example. Modified the CSV loading to handle empty strings and NULL values correctly and adjusted the handling of `event_yearmonth` to match our database. | 1: Incorrect Details updates decreased from 10,745 to 0 after the fix; 3: Reviewed the loading, validation, and merge process; 6: Tested repeated refreshes and confirmed zero additional updates. Also tested rollback by intentionally triggering an error and checking `ingestion_runs`. |
| 2026-11-12 | building | Refresh function for `src/refresh_zillow.py` | Google Gemini 3.6 | [ai/prompts/p02_refresh_zillow_prompt.txt](ai/prompts/p02_refresh_zillow.txt) | Kept `load_stage`, `merge`, and `validate`; changed the `fetch()` function so that it only reads the required metadata and target date columns, improving performance. | 3: `ai/Steps/s02_refresh_zillow.md` 7: `sql/tests/t02_refresh_zillow.sql` |
| 2026-11-15 | building | Interactive time series chart in Python | Google Gemini 3.6 | [ai/prompts/p02_TS.txt](ai/prompts/p02_TS.txt) | Changed unclear "Dollar-days" label to "Events" and clarified its meaning in a caption; added a dropdown option to filter by region (e.g. Midwest, South); rejected the exclusion of Washington DC. | 8: See `sql/tests/t02-simple-ts/Simple_TS.qmd` |

## AI extensions

> One per phase: something AI helped you build that goes beyond what you would otherwise have done, verified with check 7 or deeper. One paragraph each: what it is, what it does for the client, and how you checked it, with links.

### Building: Geocoder API Loader

The AI helped us build the geocoder API loader beyond what I would have otherwise done. This loader was essential to match longitude and latitude from the `stations` table to the corresponding FIPS code, so that the FIPS code could be used in essential join statements with `county_population` and `zillow_county_monthly` to answer the second client question. Through joining on FIPS code, we can know when each county experiences severe weather events recorded by the local weather stations, and from there we can measure the severe weather exposure to property or person. Since spatial keys constituted material that we had not yet covered in lectures, we resorted to AI to help build the loader. The prompt is linked here: [ai/prompts/p02_geocoder_api.txt](ai/prompts/p02_geocoder_api.txt). We performed check 7 with a number of tests in [sql\\tests\\t02_geocoder_api.sql](sql\tests\t02_geocoder_api.sql). We inserted into the stations table a row with NULL values for elevation and state and checked that the SELECT statement in the API loader accepts the row. We also performed an empty input test, ensuring that the UPDATE statement in the loader does nothing when given a station ID that does not exist. Finally, we checked one example from the stations table and verified that its longitude and latitude did correspond to its assigned FIPS code.

### Receiving: [name]

## Receivers' check of a builder entry

> Which builder row you checked, what you did to verify it yourselves, and what you found.
