# Performance

## Engine only (measured)

Release build of `msgiq-bench` in WSL Ubuntu on a Windows laptop (Intel i3,
8 GB), single thread, 26 December 2026. Raw output:
`docs/results/engine-benchmark-wsl.txt`.

| Messages | Generate + analyse | Rate |
|---|---|---|
| 1,000 | 0.99 s | about 1,000 per second |
| 10,000 | 7.47 s | about 1,340 per second |
| 20,000 | 15.07 s | about 1,330 per second |
| 50,000 | 44.66 s | about 1,120 per second |
| 100,000 | 81.90 s | about 1,220 per second |

This is the classifier and extractors alone: no database, no iPhone. On every
size the engine agreed with the generator's labels 100% of the time (category,
OTP code, amount, reminder kind, scam flag; no false scam flags). That shows
the engine and the generator agree with each other. It is not a measure of
accuracy on real messages, which has not been measured.

## App with its database (not yet measured)

`MsgIQTests/ScaleTests.swift` imports 1,000, 10,000, 20,000, 50,000 and
100,000 generated messages into an in-memory SwiftData store in a simulator
and times import, counts, the first inbox page, a text search, the finance
summary and a 2,000-message duplicate check. Each run prints an `APPBENCH|`
line that CI collects into `summary.txt`.

Those tests have not run yet (see TEST_RESULTS.md), so there are no app
figures. When they do run, they will be simulator figures on a build machine
with an in-memory database: faster storage than a phone, and a different
processor. Real numbers need an iPhone.

## Design choices made for scale

- Import in batches of 500 with a fresh `ModelContext` every 4,000 rows.
- Analysis runs in parallel across cores (`DispatchQueue.concurrentPerform`).
- Duplicate check by indexed fingerprint, one query per batch.
- The inbox reads conversations, not messages, and a conversation view loads
  120 messages at a time.
- Search is limited to the newest 200 matches.
- Compound indexes on (category, date), (thread, date) and (account, date).

## Known risks

- Text search uses `localizedStandardContains`, which scans. On 100,000
  messages on a phone it may be slow; a token index would be the fix.
- Unread badges are computed from a query over unread conversations.
