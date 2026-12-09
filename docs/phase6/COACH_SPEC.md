# Phase 6b — Coach chat

Behaviour references (READ-ONLY, specs only — never code):
`C:\dev\flightdeck\docs` and `C:\dev\streak-plus\docs\plus`. This file is
the Orbit spec; where they differ, this file wins. Phase 6a fixed what a
Coach may see (`docs/phase6/INSIGHTS_SPEC.md` — `coachContext`); this
phase adds the chat that sends it to a model the owner pays for
themselves via OpenRouter.

---

## Beginner summary

The **Coach** is a chat box at the bottom of the Insights tab. You ask a
question like "How was my week?" and it answers using **only** the same
numbers you see on the four Insights cards — plus your habit names,
spending category names and plan item names. It never sees your notes,
never sees what you ate, never sees your transactions one by one.

You bring your own AI key:

1. Get a key from openrouter.ai (the owner does this — the app never
   asks for an account).
2. Settings → **Coach** → paste the key → **Save**. The key is stored in
   the phone's encrypted secure storage (Android Keystore), not in the
   database, not in any file you can browse, and never shown again —
   Settings only shows it masked (`sk-or-...wxyz`).
3. Pick a model. **Load free models** lists the OpenRouter models that
   cost nothing per token; the default is a sensible free one. The model
   choice is a normal setting, not a secret.
4. Insights → **Coach** → chat. The first time you send a message a
   notice explains exactly what leaves the phone, with a link to
   **What Coach sees** so you can read the data block yourself first.

The chat itself is honest about its limits: it is a friendly, practical
coach for one person in Kathmandu — not a doctor, not a financial
advisor. If the numbers it needs are missing it says so instead of
guessing. History lives in memory only; closing the app clears it (no
schema change, nothing stored).

---

## Data flow (in words)

```
You type a question
   │
   ▼
Coach screen builds ONE request:
   system prompt  (fixed text: friendly coach, Kathmandu, Rs, your-data-only rules)
   + "What Coach sees" block for the selected period (Week / 30 days)
   + last ≤10 chat turns (your messages + coach replies)
   │
   ▼
OpenRouterCoachClient  ──HTTPS POST /api/v1/chat/completions──▶  openrouter.ai
   Authorization: Bearer <key from secure storage>
   │
   ▼
Reply text → shown in the chat bubble. Nothing else is stored.
```

**What leaves the phone, ever:** the fixed system prompt, the
`coachContext` text (numbers, habit names, category names, plan item
names — ASCII, capped at 1500 chars), your chat messages, and the model
id. **What never leaves:** notes, food names, transaction details,
passwords, the raw database, the API key itself beyond the
Authorization header.

**Where the key lives:** `flutter_secure_storage` → Android
Keystore-backed encrypted storage. It is NOT in the drift database, NOT
in `documents/` (so a manual backup — which is a `VACUUM INTO` copy of
the DB file only — can never contain it), NOT in logs or crash text.
Android auto-backup is disabled app-wide (`android:allowBackup="false"`)
so the OS backup cannot sweep the secure-storage file either.

Orbit contacts exactly two services over the network: OpenRouter (this
spec) and `api.github.com` for the update check — that check sends no
personal data and can be turned off in Settings (DECISIONS #35).

---

## Settings → Coach section

| Control | Behaviour |
|---|---|
| API key field | obscured text field; **Save** stores it via secure storage; empty field + Save clears nothing (use Remove) |
| Saved key row | masked `sk-or-…last4`, **Test connection**, **Remove key** (confirm dialog) |
| Test connection | `GET /api/v1/key` with the stored key; snackbar result, key never printed |
| Model | text field prefilled with the default free model; **Load free models** fetches `/api/v1/models`, keeps entries whose prompt AND completion price are "0", shows them as a picker |
| Period default | Week / 30 days — seeds the period chip on the chat screen |

## Coach chat screen

- Opened from the Insights tab: the "Coming soon" row becomes a real
  **Coach** button; `/insights/coach` route.
- Header: period chip (Week / 30 days — seeded from the Coach default),
  **What Coach sees** link (existing screen), **Clear chat**.
- Quick-prompt chips: "How was my week?", "Which habit needs attention?",
  "Where is my money going?", "Am I eating on target?" — tap sends
  immediately.
- Message list: user right, coach left; loading indicator while waiting;
  error bubble with **Retry**.
- Composer: multiline text field + send button; send disabled while a
  request is in flight or the field is empty.
- First send ever (per app run — in-memory flag): a dismissible notice
  card above the composer explaining what is sent, linking to What Coach
  sees. It does not block sending.
- No key stored: friendly card explaining a key is needed + button to
  Settings → Coach. Chat UI is not shown.

## CoachClient contract

```dart
abstract class CoachClient {
  Future<CoachReply> send(CoachRequest request);
}

class CoachRequest {
  final String systemPrompt;
  final String contextBlock;   // coachContext(period) output
  final List<CoachTurn> history; // ≤10 turns, oldest→newest
  final String userMessage;
  final String model;
}
```

`OpenRouterCoachClient` uses `dart:io` `HttpClient` (the `http` package is
NOT a dependency — do not add it). POST
`https://openrouter.ai/api/v1/chat/completions`, JSON body
`{model, messages:[{role,content}...]}`, `Authorization: Bearer <key>`,
60-second timeout, non-streaming. Errors are typed (`CoachException`
subtypes), never contain the key:

| Condition | Error |
|---|---|
| no key stored | `CoachNoKeyException` |
| HTTP 401 | `CoachAuthException` (bad key) |
| HTTP 402 / 429 | `CoachLimitException` (credits / rate limit) |
| HTTP 5xx | `CoachUnavailableException` (provider down) |
| timeout / socket | `CoachTimeoutException` / `CoachOfflineException` |
| other non-200 | `CoachException` generic |

## Error states (user-facing)

- No key → card + Settings link (above).
- Bad key → "That key was rejected — check it in Settings → Coach."
- Limit/rate → "OpenRouter says the account is out of credit or rate
  limited — try again later."
- Provider down / timeout / offline → "Couldn't reach the coach — check
  your connection and try again." + Retry.
- Empty reply → "The coach didn't say anything — try again."

---

## Test plan

- **Client (fake transport)**: request JSON contains the context block
  and history but never a seeded note or food name; `Authorization`
  header present and equal to the stored key (assert on the fake, never
  print it); every error mapping above; 60s timeout path.
- **Key storage (fake secure-storage wrapper)**: save → masked display →
  remove; key value never appears in logs/`toString`.
- **Backup exclusion**: run a real export snapshot, assert the `.db`
  bytes do not contain the stored key string (key lives outside the DB
  file by construction).
- **Settings UI**: masked row, Test connection with fake client,
  Load free models filters zero-price models.
- **Chat widget tests**: no-key card; send + reply renders; error +
  Retry; quick chips send; first-send notice shows once; period switch
  changes the context block sent.
- Widget-test teardown per DECISIONS #21; `nowTickProvider` overridden;
  no sleeps / `pumpAndSettle` while ticking.
- Optional live smoke test ONLY when env `ORBIT_TEST_OPENROUTER_KEY` is
  set; skipped otherwise; the value is never written anywhere.
