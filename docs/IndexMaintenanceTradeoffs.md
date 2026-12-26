# Index maintenance tradeoffs

A covering index can improve the dashboard read while increasing storage and some write costs.

## Measured storage

| Index | Reserved pages | Used pages | Reserved MB | Used MB | Leaf pages | Depth | Avg record bytes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Original non-covering | 3,065 | 2,997 | 23.95 | 23.41 | 2,973 | 3 | 22 |
| Covering | 6,321 | 6,250 | 49.38 | 48.83 | 6,215 | 3 | 48 |

Storage increase: `(49.38 - 23.95) / 23.95 * 100 = 106.18%`.

The wider leaf row increased reserved size. Buffer pool usage, backup size, and maintenance work can increase with that extra storage. A wider index does not automatically degrade every workload.

## Measured write results

Each design was restored from the same seed backup before the write tests. Times are single controlled executions, not medians.

| Operation | Rows | Non-covering CPU ms | Covering CPU ms | Non-covering elapsed ms | Covering elapsed ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| INSERT | 1,000 | 32 | 20 | 54 | 29 |
| UPDATE AppointmentFee | 1,000 | 5 | 30 | 7 | 34 |
| UPDATE Notes | 1,000 | 6 | 7 | 8 | 10 |
| DELETE | 1,000 | 314 | 277 | 69 | 65 |
| INSERT | 10,000 | 124 | 127 | 191 | 178 |
| UPDATE AppointmentFee | 10,000 | 45 | 409 | 50 | 421 |
| UPDATE Notes | 10,000 | 53 | 116 | 58 | 127 |
| DELETE | 10,000 | 432 | 524 | 221 | 192 |

`AppointmentFee` is an INCLUDE column of the covering index. Updating it was more expensive with the covering index in these measurements, especially for 10,000 rows.

`Notes` is not part of either dashboard index. The 10,000-row Notes update was still slower with the covering index in this run. Not every UPDATE has identical maintenance overhead, and a single run is not a universal write-penalty percentage.

INSERT and DELETE results were mixed. Do not claim that the covering index always slows every write, or that it never does.
