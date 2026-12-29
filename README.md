# Life Manager

An offline Flutter app (iPhone, Android and Windows desktop) for tracking, managing and growing in every key area of life.
No backend, no account. Data is stored in a local SQLite file, encrypted with SQLCipher on mobile.

- Design document: [`../Life-Manager-App.md`](../Life-Manager-App.md)
- UX/UI prototype: [`../prototype/index.html`](../prototype/index.html)
- Setup and platform configuration: [`SETUP.md`](SETUP.md)

## Features (v1.0)

| Area | What's included |
|---|---|
| Home | Life Score, Life Wheel (radar), 4 summary cards, today's focus, check-in, streaks, nudges, Day / Month / Year |
| Activities | 148 suggested daily / monthly / yearly activities across 13 life areas, custom activities, checkbox / number / duration / rating / money / note inputs, streaks, heatmaps |
| Life areas | One reusable Day / Month / Year screen per area, metric charts, mood, goals, journal notes; contacts (Relationships), reading list (Learning), priorities + Pomodoro (Time) |
| Routine | Daily check-in (mood, energy, stress, sleep, gratitude, Daily 5 Questions, top 3 priorities), weekly review with 1–10 area ratings, Eisenhower priorities, journal with prompts and area tags |
| Goals | Measurable goals, milestones, deadlines, investment-linked savings goals |
| Money | Expenses / income, monthly budgets with alerts, need vs want, recurring bills / salary / SIPs, investments (holdings, valuations, allocation, growth), debts, net worth |
| Time | Start / stop timer, manual entries, Pomodoro, timeline, time by area, productive vs unproductive, planned vs actual, burnout warning |
| Stats | On-device insights, this month vs last month, XP / levels / badges, monthly summary and year in review with PDF export |
| Privacy | SQLCipher-encrypted mobile data and password-protected backups; Windows local SQLite and backups are unencrypted |
| Reminders | Local notifications for activities, check-in, birthdays and bills |
| Health | Import steps and sleep from Health Connect / HealthKit |

## Project structure

```
lib/
├── main.dart                 # opens the encrypted DB, starts the app
├── app/                      # MaterialApp, theme + palette, bottom navigation shell
├── data/                     # models, schema, seed data, repositories (SQL)
├── domain/                   # dates/periods, scoring, insights, badges (pure Dart)
├── services/                 # DB open/backup, security, notifications, PDF, health
├── state/                    # Riverpod providers and shared loaders
├── shared/                   # widgets, custom-painted charts, formatting
└── features/                 # one folder per screen
test/
├── domain_test.dart          # dates, scoring, formatting, models
├── database_test.dart        # schema + repositories on real SQLite (sqflite_common_ffi)
└── widget_test.dart          # charts and widgets
```

## Tech notes

- **Database:** `sqflite_sqlcipher` (SQLite + SQLCipher) on Android/iOS and `sqflite_common_ffi` on Windows. Windows database files and `.lmdb` backups are not encrypted at rest.
- **State:** `flutter_riverpod`. Every write calls `afterChange()`, which bumps a revision counter so screens reload, then checks for newly earned badges.
- **Charts:** drawn with `CustomPainter` following the prototype's validated palette (`lib/app/theme.dart`).
- **Scoring:** see `lib/domain/scoring.dart` and section 11.3 of the design doc.
