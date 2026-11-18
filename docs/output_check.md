### Schema Size vs. 8 GB Budget

| total_schema_size | size_mb | pct_of_8gb_budget |
| --- | --- | --- |
| 3850 MB | 3850.1 | 47.0 |

### Table Row Counts, Newest Dates & Sizes

| table_name | row_count | newest_loaded | table_size |
| --- | --- | --- | --- |
| acs_county | 12887 | 2024 | 1312 kB |
| county_population | 15720 | 2025 | 1840 kB |
| ghcn_daily_wide | 14010736 | 2026-11-14 | 0 bytes |
| ghcn_inventory | 327630 | 2026 | 37 MB |
| nws_zone_county | 33269 | 2026-04-16 | 4184 kB |
| state_seasonal_weather_exposure | 1000 | 2025 | 328 kB |
| stations | 24730 |  | 6080 kB |
| storm_details_10yr | 711827 | 2025-12-31 | 660 MB |
| storm_details_60yr | 1990888 | 2025-12-31 | 1565 MB |
| storm_fatalities_10yr | 10841 | 2025-12-29 | 2824 kB |
| storm_locations_10yr | 635588 |  | 96 MB |
| zillow_county_monthly | 214892 | 2026-10-31 | 61 MB |

### Recent Ingestion Runs

| run_id | source | started_at | rows_staged | rows_inserted | rows_updated |
| --- | --- | --- | --- | --- | --- |
| 329 | Zillow County Home Value Estimates | 2026-11-17 20:49:49.125289+00:00 | 709865 | 495035 | 0 |
| 328 | GHCN Daily Meteorological Data | 2026-11-17 20:44:55.136335+00:00 | 1916885 | 12060 | 3377 |
| 322 | US Census County Population Estimates | 2026-11-17 20:35:43.595378+00:00 | 15720 | 0 | 0 |
| 321 | Zillow County Home Value Estimates | 2026-11-17 20:07:26.593755+00:00 | 214830 | 3870 | 210960 |
| 319 | GHCN Stations and Inventory Data | 2026-11-16 15:35:52.356335+00:00 | 327625 | 1 | 57 |
| 318 | GHCN Stations and Inventory Data | 2026-11-16 15:35:52.356335+00:00 | 24730 | 0 | 0 |
| 317 | Zillow County Home Value Estimates | 2026-11-16 02:11:45.207894+00:00 | 323060 | 323060 | 0 |
| 316 | Census ACS 5-year county (B01003, B25077) | 2026-11-16 02:11:37.182790+00:00 | 12887 | 12887 | 0 |
| 315 | GHCN Daily Meteorological Data | 2026-11-15 20:20:49.867566+00:00 | 1908863 | 0 | 0 |
| 313 | https://www.ncei.noaa.gov/pub/data/ghcn/daily/by_year/2026.csv.gz | 2026-11-15 19:50:16.723106+00:00 | 1908863 | 1815 | 1231 |

### Sample: stations

| station_id | name | state | lat | lon | elevation | fips |
| --- | --- | --- | --- | --- | --- | --- |
| USC00044374 | JESS VALLEY | CA | 41.2706 | -120.2983 | 1621.20 | 06049 |
| USC00053655 | GUFFEY 5 N | CO | 38.8167 | -105.5333 | 2745.00 | 08093 |
| USC00107628 | REUBENS | ID | 46.3333 | -116.55 | 1074.10 | 16069 |

### Sample: ghcn_inventory

| station_id | lat | lon | element | first_year | last_year |
| --- | --- | --- | --- | --- | --- |
| USC00010008 | 31.5703 | -85.2483 | PRCP | 1948 | 2014 |
| USC00010008 | 31.5703 | -85.2483 | SNOW | 1948 | 2010 |
| USC00010008 | 31.5703 | -85.2483 | SNWD | 1948 | 2010 |

### Sample: ghcn_daily_wide

| station_id | obs_date | tmax | tmin | prcp | snow | wt03 | wt05 | wsf5 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| USC00053496 | 2026-03-13 | 100 | 6 | 0 | 0.0 |  |  |  |
| USW00054767 | 2026-06-13 | 306 | 161 | 0 |  |  |  |  |
| USW00014858 | 2026-10-09 | 156 | -6 | 0 |  |  |  |  |

### Sample: storm_details_10yr

| begin_yearmonth | begin_day | begin_time | end_yearmonth | end_day | end_time | episode_id | event_id | state | state_fips | year | month_name | event_type | cz_type | cz_fips | cz_name | wfo | begin_date_time | cz_timezone | end_date_time | injuries_direct | injuries_indirect | deaths_direct | deaths_indirect | damage_property | damage_crops | source | magnitude | magnitude_type | flood_cause | category | tor_f_scale | tor_length | tor_width | tor_other_wfo | tor_other_cz_state | tor_other_cz_fips | tor_other_cz_name | begin_range | begin_azimuth | begin_location | end_range | end_azimuth | end_location | begin_lat | begin_lon | end_lat | end_lon | episode_narrative | event_narrative | data_source |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201509 | 18 | 1544 | 201509 | 18 | 1553 | 99979 | 602745 | ILLINOIS | 17 | 2015 | September | Tornado | C | 197 | WILL | LOT | 18-SEP-15 15:44:00 | CST-6 | 18-SEP-15 15:53:00 | 0 | 0 | 0 | 0 | 70000 | 0 | Emergency Manager |  |  |  |  | EF1 | 2.6 | 50 |  |  |  |  | 3 | NNE | ANDRES | 4 | W | MONEE | 41.4164 | -87.86 | 41.4266 | -87.8119 | A low pressure system moved towards northern Illinois during the evening hours, causing thunderstorms to develop in the afternoon and evening hours across northern Illinois and northwest Indiana. A moist environment helped to produce heavy rainfall across portions of northern Illinois. A brief tornado occurred across the Frankfort-Monee area. As the storm moved over northwest Indiana hail and wind damage occurred. | A spotter was located near Green Garden Rd and Harlem and spotted the tornado looking southwest. Damage to a roof and wood swing set was reported at one home. Four to five homes suffered minor roof damage. Six tall trees were snapped and other trees were blown down, including 20 trees at a country club. | CSV |
| 201501 | 27 | 1200 | 201501 | 28 | 400 | 92561 | 559139 | NEW HAMPSHIRE | 33 | 2015 | January | Winter Storm | Z | 12 | EASTERN HILLSBOROUGH | GYX | 27-JAN-15 12:00:00 | EST-5 | 28-JAN-15 04:00:00 | 0 | 0 | 0 | 0 | 0.00K | 0.00K | Official NWS Observations |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  | An area of low pressure developed off the Delmarva peninsula on Monday, January 26th,  and intensified rapidly as it moved slowly northward through the 27th.  Snow spread northward across the region Monday night and became heavy on Tuesday, the 27th.   Winds became strong during the day Tuesday leading to blizzard conditions at times along and inland from the coast.  The snow persisted into Tuesday night in many areas with blowing and drifting snow.   Along the coast, large waves combined with a storm surge produced coastal flooding and splash over.  In Hampton, the Tuesday morning tide was 1.43 feet above flood levels (see graph below), inundating many streets on the bay side of town.  \|\|Snowfall amounts ranged from 10 to more than 30 inches across much of the southeastern part of the state.  Elsewhere, amounts were generally 6 to 14 inches with some lower amounts in the Connecticut River Valley. | Once blizzard conditions subsided, snow and blowing snow continued into the early morning hours of the 28th. | CSV |
| 201501 | 24 | 700 | 201501 | 24 | 2100 | 92625 | 555067 | NEW HAMPSHIRE | 33 | 2015 | January | Heavy Snow | Z | 12 | EASTERN HILLSBOROUGH | GYX | 24-JAN-15 07:00:00 | EST-5 | 24-JAN-15 21:00:00 | 0 | 0 | 0 | 0 | 0.00K | 0.00K | Trained Spotter |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  | An area of low pressure moving rapidly northeast along the East Coast on the 24th brought heavy snow to extreme southeastern New Hampshire.  Snowfall amounts of 4 to 8 inches were reported in Rockingham and eastern Hillsborough Counties. |  | CSV |

### Sample: storm_fatalities_10yr

| fat_yearmonth | fat_day | fat_time | fatality_id | event_id | fatality_type | fatality_date | fatality_age | fatality_sex | fatality_location | event_yearmonth |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201505 | 24 | 0 | 28999 | 581658 | D | 05/24/2015 00:00:00 | 6 | M | Permanent Home |  |
| 201508 | 30 | 0 | 29351 | 602095 | D | 08/30/2015 00:00:00 | 50 | F | Under Tree |  |
| 201510 | 3 | 0 | 29225 | 597789 | D | 10/03/2015 00:00:00 | 9 | M | In Water |  |

### Sample: storm_locations_10yr

| yearmonth | episode_id | event_id | location_index | range | azimuth | location | latitude | longitude | lat2 | lon2 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 201506 | 95346 | 591920 | 2 | 2.08 | NE | SOUTH PLATTE | 39.42 | -105.141 | 3925200 | 1058460 |
| 201506 | 95346 | 591920 | 3 | 3.5 | S | SOUTH PLATTE | 39.35 | -105.181 | 3921000 | 10510860 |
| 201506 | 95346 | 591920 | 4 | 5.99 | SE | BUFFALO CREEK | 39.31 | -105.204 | 3918600 | 10512240 |

### Sample: storm_details_60yr

| begin_yearmonth | begin_day | begin_time | end_yearmonth | end_day | end_time | episode_id | event_id | state | state_fips | year | month_name | event_type | cz_type | cz_fips | cz_name | wfo | begin_date_time | cz_timezone | end_date_time | injuries_direct | injuries_indirect | deaths_direct | deaths_indirect | damage_property | damage_crops | source | magnitude | magnitude_type | flood_cause | category | tor_f_scale | tor_length | tor_width | tor_other_wfo | tor_other_cz_state | tor_other_cz_fips | tor_other_cz_name | begin_range | begin_azimuth | begin_location | end_range | end_azimuth | end_location | begin_lat | begin_lon | end_lat | end_lon | episode_narrative | event_narrative | data_source |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 196504 | 19 | 1350 | 196504 | 19 | 1350 |  | 9979216 | ALABAMA | 1 | 1965 | April | Hail | C | 97 | MOBILE |  | 19-APR-65 13:50:00 | CST | 19-APR-65 13:50:00 | 0 | 0 | 0 | 0 | 0 | 0 |  | 2.00 |  |  |  |  | 0 | 0 |  |  |  |  |  |  |  |  |  |  | 30.58 | -88.08 |  |  |  |  | PUB |
| 196501 | 25 | 2150 | 196501 | 25 | 2150 |  | 10062822 | MISSOURI | 29 | 1965 | January | Tornado | C | 19 | BOONE |  | 25-JAN-65 21:50:00 | CST | 25-JAN-65 21:50:00 | 0 | 0 | 0 | 0 | .03K | 0 |  | 0 |  |  |  | F0 | .1 | 10 |  |  |  |  |  |  |  |  |  |  | 38.78 | -92.27 |  |  |  |  | PUB |
| 196504 | 12 | 427 | 196504 | 12 | 427 |  | 10077976 | NEW YORK | 36 | 1965 | April | Hail | C | 0 |  |  | 12-APR-65 04:27:00 | CST | 12-APR-65 04:27:00 | 0 | 0 | 0 | 0 | 0 | 0 |  | 1.00 |  |  |  |  | 0 | 0 |  |  |  |  |  |  |  |  |  |  | 40.7 | -72.68 |  |  |  |  | PUB |

### Sample: zillow_county_monthly

| region_id | fips | region_name | state | metro | size_rank | obs_date | zhvi |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2074 | 55135 | Waupaca County | WI |  | 982 | 2021-01-31 | 188253.33 |
| 2461 | 53047 | Okanogan County | WA |  | 1161 | 2021-01-31 | 244797.34 |
| 224 | 30047 | Lake County | MT |  | 1442 | 2021-01-31 | 372699.23 |

### Sample: county_population

| fips | obs_year | state_name | county_name | population |
| --- | --- | --- | --- | --- |
| 01001 | 2021 | Alabama | Autauga County | 59207 |
| 01003 | 2021 | Alabama | Baldwin County | 239450 |
| 01005 | 2021 | Alabama | Barbour County | 24510 |

### Sample: acs_county

| fips | acs_year | population | population_moe | median_home_value | median_home_value_moe |
| --- | --- | --- | --- | --- | --- |
| 01001 | 2021 | 58239 |  | 164900 | 6871 |
| 01003 | 2021 | 227131 |  | 226600 | 5984 |
| 01005 | 2021 | 25259 |  | 89500 | 11054 |

### Sample: nws_zone_county

| vintage | state_abbr | state_fips | zone | zone_name | cwa | fips | county_name |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2022-03-22 | AL | 01 | 1 | Lauderdale | HUN | 01077 | Lauderdale |
| 2022-03-22 | AL | 01 | 2 | Colbert | HUN | 01033 | Colbert |
| 2022-03-22 | AL | 01 | 3 | Franklin | HUN | 01059 | Franklin |

### Sample: state_seasonal_weather_exposure

| state_name | obs_year | season | total_state_population | hail_person_days | thunder_person_days | wind_person_days | rain_person_days | snow_person_days | total_person_days | hail_dollar_days | thunder_dollar_days | wind_dollar_days | rain_dollar_days | snow_dollar_days | total_dollar_days |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Alabama | 2021 | 1_Winter | 4869839 | 0E-24 | 5.0787574291470416 | 0.33369850625451888656 | 6.9814995937237350 | 0.08194644627881948459 | 9.4700342249507633 | 0E-28 | 5.1528849319129158 | 0.33905236032534472784 | 7.1301470810476559 | 0.09094319359822721103 | 12.7130275668841437 |
| Alabama | 2021 | 2_Spring | 4869839 | 0.18133556366031813372 | 10.5068167551329726 | 0.94185577798362533135 | 11.6984586143402277 | 0E-24 | 16.2262633323196106 | 0.23493269225458225351 | 10.5524077859885942 | 0.87617415167318971899 | 11.8985623306251820 | 0E-28 | 23.5620769605415481 |
| Alabama | 2021 | 3_Summer | 4869839 | 0E-24 | 25.2581873856610044 | 0.45300573591857964914 | 14.9084265414113280 | 0E-24 | 33.5831535703747085 | 0E-28 | 25.2409212914047974 | 0.38061390200145860118 | 15.5281240631748168 | 0E-28 | 41.1496592565810728 |
