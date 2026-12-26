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

## App with its database (simulator)

Run 51942024133, iPhone 17e simulator on a GitHub build machine, in-memory
SwiftData store. Seconds.

| Messages | Import | Per second | Counts | First inbox page | Text search | Finance summary | 2,000 duplicates refused | Conversations |
|---|---|---|---|---|---|---|---|---|
| 1,000 | 1.08 | 927 | 0.004 | 0.001 | 0.006 | 0.015 | 0.50 | 173 |
| 10,000 | 11.36 | 880 | 0.044 | 0.001 | 0.012 | 0.130 | 1.05 | 1,543 |
| 20,000 | 45.24 | 442 | 0.201 | 0.002 | 0.021 | 0.423 | 1.53 | 3,092 |
| 50,000 | 79.20 | 631 | 0.535 | 0.003 | 0.013 | 0.825 | 1.18 | 7,589 |
| 100,000 | 152.37 | 656 | 1.178 | 0.001 | 0.013 | 1.990 | 1.41 | 14,609 |

Read these with care:

- A simulator on a shared build machine is not an iPhone, and an in-memory
  store is faster than a phone's storage. No claim about speed on a phone can
  be made from them.
- They move between runs. The same 1,000-message import took 1.08 s and 2.36 s
  in one run, and the previous run imported 20,000 in 33.9 s against 45.2 s here.
- Text search stops at 200 matches, so its time says little about a rare word.
- The Finance summary reads every payment and reached 2 s at 100,000 messages.
  On a phone that will be noticeable.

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
