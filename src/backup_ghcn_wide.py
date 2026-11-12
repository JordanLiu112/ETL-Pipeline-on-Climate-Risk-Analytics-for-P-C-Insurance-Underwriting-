import os
import time
import gzip
from course_db import connect

OUTPUT_DIR = "data"
OUTPUT_FILE = os.path.join(OUTPUT_DIR, "ghcn_daily_wide_backup.csv.gz")

def run_backup():
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    
    print(f"Starting database backup: comet.ghcn_daily_wide -> {OUTPUT_FILE}...")
    start_time = time.time()
    
    try:
        with connect() as conn:
            with conn.cursor() as cursor:
                query = "COPY (SELECT * FROM comet.ghcn_daily_wide) TO STDOUT WITH (FORMAT CSV, HEADER)"
                with gzip.open(OUTPUT_FILE, "wb") as f:
                    with cursor.copy(query) as copy:
                        for data in copy:
                            f.write(data)
                
        elapsed = time.time() - start_time
        file_size_mb = os.path.getsize(OUTPUT_FILE) / (1024 * 1024)
        
        print(f"Backup successfully completed in {elapsed:.1f} seconds!")
        print(f"File saved: {OUTPUT_FILE} ({file_size_mb:.2f} MB)")
        
    except Exception as e:
        print(f"Backup failed: {e}")

if __name__ == "__main__":
    run_backup()