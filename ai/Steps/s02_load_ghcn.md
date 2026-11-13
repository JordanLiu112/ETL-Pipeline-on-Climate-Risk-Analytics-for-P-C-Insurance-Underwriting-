Steps for src/load_ghcn.py

1. PATH
Starts by identifying the paths pointing to .csv.gz files in data/raw/GHCN. There's a safety to make sure it ignores metadata stream clutter like .csv.gz:Zone.Identifier which causes it to load the file multiple times. 

2. WITH CONNECT
Starts the atomic transaction. If the load process fails halfway, all changes are rolled back. The load is all-or-nothing. 

3. TRUNCATE
Clears the target table at the start of the transaction so that the loader is idempotent. Running the file twice loads the data into the target table, clears the data, and then reloads the data. No UNIQUE keys were used to speed up the load process, since the data is very large.

4. COPY...FROM STDIN
Tells PostgreSQL to switch to bulk copy mode and drop the command parser, so that values are not entered into SQL text. 

5. TARGET_ELEMENTS and TARGET_STATIONS
Filters for only USW and USC stations and severe weather elements in the data, so only those rows get loaded into the target table. This saves time and reduces the number of rows being loaded from 100M+ to ~50M. The target elements and target station types can be easily adjusted by receivers at the top of the file. 

5. Bulk copy
copy.write(line) writes raw CSV line bytes directly into PostgreSQL's internal table storage manager. 

6. Iteration
The loader repeats the process for every csv.gz file detected in data/raw/GHCN/, while printing regular progress updates in the terminal. Once all files have been loaded, all changes are committed together. If the process fails halfway, all changes are rolled back. 