# Apex governor measurements

The table separates execute-scope measurements from complete job totals. A dash means a metric is unrecorded, unavailable or inapplicable. CPU is milliseconds and heap is bytes.

| Observation                                                              | SOQL statements / rows | DML statements / rows | CPU |    Heap | Event attempts / enqueue accepted |
| ------------------------------------------------------------------------ | ---------------------: | --------------------: | --: | ------: | --------------------------------: |
| Topic 8.11 cap procedure assertion, 200 screening inserts                |                  0 / 0 |               — / 200 |   — |       — |                                 — |
| Topic 8.11 cap procedure assertion, 200 enrollment inserts               |                  3 / — |               — / 200 |   — |       — |                                 — |
| Topic 8.10, seeded metrics page                                          |                  3 / — |                 0 / 0 |   — |       — |                                 — |
| Topic 8.10, Trial options                                                |                  1 / — |                 0 / 0 |   — |       — |                                 — |
| Topic 8.8, 10 Sites, one execute, finish-recorded maximum                |                  0 / 0 |                2 / 11 |  18 |   8,288 |                   1 / 1 job total |
| Topic 8.8, rerun of 10 Sites, two executes, finish-recorded scope maxima |                  0 / 0 |                 1 / 5 |   8 |   4,987 |                   0 / 0 job total |
| Topic 8.11, 200 Sites, execute debug sample                              |                  0 / 0 |               2 / 400 | 130 | 227,598 |                         200 / 200 |
| Topic 8.11, 200 Sites, finish-recorded execute maxima                    |                  0 / 0 |               2 / 400 | 129 | 227,289 |                         200 / 200 |
| Topic 8.11, stale Site scope, execute debug sample                       |                  0 / 0 |                 3 / 6 |  29 |  33,994 |                             2 / 2 |
| Topic 8.11, stale Site scope, finish-recorded execute maxima             |                  0 / 0 |                 3 / 6 |  29 |  33,692 |                             2 / 2 |

| Topic 8.12, 401 enrollment candidates, partial insert | 6 / 5 | 1 / 401 | — | 58,028 before, 76,600 after | 0 / 0 |

The 401-row figures are synchronous Limits deltas across the partial insert, except heap, which is two point samples. Its reported CPU delta of -102 ms is unusable. Phase 12 should measure the operation in its own transaction. The two 200-row Participant figures above are assertions from the retained cap procedure.

The 200-Site scope used one Site update statement and one Publish After Commit event DML statement. The stale-record scope added an Error Log insert to its three attempted Site updates and two event rows. The finish Info log uses its own DML statement and row outside the execute scope. Metrics are samples taken at different points in the code. The retained local measurements are `logs/topic-8.11/batch-200-measurements.txt` and `logs/topic-8.11/stale-record/stale-record-measurements.txt`. See [verification procedures](test-summary.md#reproduction).

## Expected behavior and remaining measurements

- Candidate cap path uses up to three SOQL statements per trigger chunk. Ten candidate chunks for 2,000 rows imply up to 30 initial queries before partial-save retries or other automation. A same-Trial move can use mapping alone. A noncandidate Screening insert takes the no-query path.
- A dashboard page generally uses three queries. Empty results skip the deviation aggregate. Trial options use one query.
- Batch start opens a query locator. Execute uses custom metadata access without SOQL, and bulk writes Site updates, eligible events and any buffered logs. Start, execute and finish have separate transaction limits.
- Controller query-row usage, CPU and heap remain unmeasured. Participant CPU, retry-specific costs and remaining multi-chunk headroom need further measurement. The isolated batch measurements do not establish org-wide event throughput or subscriber delivery.
- Concurrent enrollment, row-lock waits and post-Apex volume performance remain Phase 12. The Phase 7 56,251-record dataset exercise measured loading and data integrity before the full Apex architecture.
