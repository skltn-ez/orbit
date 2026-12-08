# Phase 6b — Coach cards

Follows `docs/phase6/COACH_SPEC.md`. This file adds one thing to the chat:
**Orbit cards written by the app, not by the model**.

---

## Beginner summary

The Coach is a text model. It is good at noticing patterns and bad at
drawing your data: it rounds numbers, forgets units and can make a chart
look right while being wrong.

So the app flips the job around. The model is allowed to ask for **one or
two Orbit cards** with a short tag, and Orbit draws them from the phone's
own database — the same widgets the Insights, Fuel, Wallet and Plan tabs
use. Whatever the model wrote about those numbers, the card next to its
text shows the real ones.

```
Coach reply (from OpenRouter):
   "Your sleep streak is carrying the week.
    [[card:habits_week]]
    Keep the gym slot on Monday."

Orbit shows:
   ┌───────────────────────────────┐
   │ "Your sleep streak is carrying │
   │  the week."                    │
   │ ┌─ Habits ─────── 67% ───────┐ │   ← drawn from the phone DB
   │ │ 2 of 3 scheduled days      │ │
   │ └────────────────────────────┘ │
   │ "Keep the gym slot on Monday." │
   └───────────────────────────────┘
```

Nothing new leaves the phone. The tag is a few characters of text; the
numbers behind the card were already local, and the model still only ever
receives the "What Coach sees" block.

---

## The card list

Seven ids. Each one is a compact version of a widget that already exists
in the app — no second implementation, no second copy of the maths.

| id              | What it shows                                              | Reuses                                                   | Tap goes to |
| --------------- | ---------------------------------------------------------- | -------------------------------------------------------- | ----------- |
| `habits_week`   | Completion % for the chat's period, done/scheduled days, best and weakest habit | `HabitsInsightCard` (Insights tab card)                  | Today       |
| `fuel_today`    | Average kcal on logged days, days on target, weight change | `FuelInsightCard` (Insights tab card)                    | Fuel        |
| `weight_trend`  | 30-day weigh-in chart with its moving-average line         | `WeightChart` + `weightDashboardProvider`                | Weight      |
| `wallet_month`  | This month's income / expense / net + daily spend bars     | `WalletSummaryCard` (Wallet tab summary)                 | Wallet      |
| `budget_status` | Overall + per-category budget usage                        | `WalletBudgetCard` (Wallet tab budget card)              | Wallet      |
| `plan_today`    | The next block still to start today                        | `PlanNextUpCard` (Plan tab "Next up" card)               | Plan        |
| `next_exam`     | The soonest exam in the next 30 days, with a countdown     | `PlanExamCard` (Plan tab exam chip)                      | Plan        |

Every card is small: one to three lines plus, where it exists, the same
progress bar or chart the tab shows. An area with no data shows an honest
one-line empty state ("No weigh-ins yet.") — never a zero dressed up as a
number.

---

## Tag format

A card is requested by a line of its own in the reply:

```
[[card:habits_week]]
```

Rules the parser enforces (`lib/features/coach/domain/coach_card_tags.dart`):

1. The tag must be **the whole line** (leading/trailing spaces are fine).
2. The id must be one of the seven above, lower-case, exactly as written.
3. Unknown ids (`[[card:mood]]`) and malformed tags (`[[card:]]`,
   `[[card:habits_week`) are **dropped silently** — no error, no visible
   bracket text.
4. At most **2 cards per reply**; a third is dropped.
5. A tag is **never shown as text**, even when it is glued into a
   sentence: stray tag fragments are removed from the surrounding text.

Text between tags stays normal chat text and goes through the existing
tiny markdown renderer (`docs`-free: bold runs and `- ` bullets only).

---

## System prompt rules

The prompt lists every allowed id with one line on when to use it, and
says:

- use **at most 2 cards**, only when a card directly answers the question;
- **never write numbers that the card already shows** — the card is the
  number, the prose is the point;
- keep every existing rule (your data only, short insight-first answers,
  plain text, no disclaimers unless health/medicine/money risk).

---

## What stays true

- **No schema change.** Cards read live providers; nothing is stored, and
  chat history is still memory-only.
- **No extra network traffic.** The tag is text inside the reply Orbit
  already fetches; the phone sends nothing additional to OpenRouter.
- **No duplicated maths.** A card reuses the widget and provider the tab
  uses, so a card can never disagree with its tab.
