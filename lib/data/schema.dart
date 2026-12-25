/// SQLite schema (design doc Section 10). Single user, so there is no user_id.
const schemaStatements = <String>[
  '''
  CREATE TABLE profile (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    name TEXT NOT NULL,
    currency TEXT NOT NULL DEFAULT 'USD',
    core_values TEXT,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE settings (
    key TEXT PRIMARY KEY,
    value TEXT
  )''',
  '''
  CREATE TABLE life_areas (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    key TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    icon TEXT NOT NULL,
    color TEXT NOT NULL,
    sort_order INTEGER NOT NULL,
    is_focus INTEGER NOT NULL DEFAULT 1
  )''',
  '''
  CREATE TABLE activity_templates (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    area_id INTEGER NOT NULL REFERENCES life_areas(id),
    title TEXT NOT NULL,
    frequency TEXT NOT NULL CHECK (frequency IN ('daily','weekly','monthly','yearly')),
    input_type TEXT NOT NULL CHECK (input_type IN ('checkbox','number','duration','rating','money','text')),
    unit TEXT,
    default_target REAL,
    agg_type TEXT NOT NULL CHECK (agg_type IN ('avg','sum','count','last'))
  )''',
  '''
  CREATE TABLE user_activities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    template_id INTEGER REFERENCES activity_templates(id),
    area_id INTEGER NOT NULL REFERENCES life_areas(id),
    title TEXT NOT NULL,
    frequency TEXT NOT NULL CHECK (frequency IN ('daily','weekly','monthly','yearly')),
    times_per_period INTEGER NOT NULL DEFAULT 1,
    input_type TEXT NOT NULL,
    unit TEXT,
    target REAL,
    agg_type TEXT NOT NULL,
    due_day INTEGER,
    due_month INTEGER,
    reminder_time TEXT,
    active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE activity_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_activity_id INTEGER NOT NULL REFERENCES user_activities(id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    value REAL NOT NULL DEFAULT 1,
    note TEXT,
    UNIQUE (user_activity_id, date)
  )''',
  'CREATE INDEX idx_logs_date ON activity_logs(date)',
  '''
  CREATE TABLE check_ins (
    date TEXT PRIMARY KEY,
    mood INTEGER CHECK (mood BETWEEN 1 AND 5),
    energy INTEGER CHECK (energy BETWEEN 1 AND 5),
    stress INTEGER CHECK (stress BETWEEN 1 AND 5),
    sleep_hours REAL,
    gratitude TEXT,
    q_body INTEGER, q_learning INTEGER, q_relationship INTEGER,
    q_goals INTEGER, q_values INTEGER
  )''',
  '''
  CREATE TABLE daily_priorities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,
    title TEXT NOT NULL,
    area_id INTEGER REFERENCES life_areas(id),
    important INTEGER NOT NULL DEFAULT 1,
    urgent INTEGER NOT NULL DEFAULT 0,
    done INTEGER NOT NULL DEFAULT 0
  )''',
  'CREATE INDEX idx_prio_date ON daily_priorities(date)',
  '''
  CREATE TABLE weekly_reviews (
    week_start TEXT PRIMARY KEY,
    went_well TEXT,
    to_improve TEXT,
    next_focus TEXT
  )''',
  '''
  CREATE TABLE area_ratings (
    area_id INTEGER NOT NULL REFERENCES life_areas(id),
    week_start TEXT NOT NULL,
    rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 10),
    PRIMARY KEY (area_id, week_start)
  )''',
  '''
  CREATE TABLE goals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    area_id INTEGER NOT NULL REFERENCES life_areas(id),
    title TEXT NOT NULL,
    target_value REAL,
    current_value REAL DEFAULT 0,
    unit TEXT,
    deadline TEXT,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','done','dropped')),
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE milestones (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    goal_id INTEGER NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    done INTEGER NOT NULL DEFAULT 0,
    sort_order INTEGER NOT NULL DEFAULT 0
  )''',
  '''
  CREATE TABLE journal_entries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,
    prompt TEXT,
    text TEXT NOT NULL,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE journal_entry_areas (
    entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
    area_id INTEGER NOT NULL REFERENCES life_areas(id),
    PRIMARY KEY (entry_id, area_id)
  )''',
  '''
  CREATE TABLE contacts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    relation TEXT,
    birthday TEXT,
    contact_every_days INTEGER
  )''',
  '''
  CREATE TABLE contact_interactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    contact_id INTEGER NOT NULL REFERENCES contacts(id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    type TEXT,
    note TEXT
  )''',
  '''
  CREATE TABLE books (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    author TEXT,
    total_pages INTEGER,
    pages_read INTEGER NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'reading' CHECK (status IN ('to_read','reading','finished')),
    started_on TEXT,
    finished_on TEXT
  )''',
  '''
  CREATE TABLE badges (
    badge_key TEXT PRIMARY KEY,
    earned_on TEXT NOT NULL
  )''',
  '''
  CREATE TABLE transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    type TEXT NOT NULL CHECK (type IN ('income','expense')),
    amount_cents INTEGER NOT NULL,
    category TEXT NOT NULL,
    is_need INTEGER NOT NULL DEFAULT 1,
    note TEXT,
    date TEXT NOT NULL,
    recurring_id INTEGER REFERENCES recurring_items(id) ON DELETE SET NULL
  )''',
  'CREATE INDEX idx_tx_date ON transactions(date)',
  '''
  CREATE TABLE budgets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    category TEXT NOT NULL,
    amount_cents INTEGER NOT NULL,
    period TEXT NOT NULL CHECK (period IN ('monthly','yearly')),
    UNIQUE (category, period)
  )''',
  '''
  CREATE TABLE recurring_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL CHECK (kind IN ('expense','income','investment')),
    title TEXT NOT NULL,
    amount_cents INTEGER NOT NULL,
    category TEXT,
    investment_id INTEGER REFERENCES investments(id) ON DELETE CASCADE,
    frequency TEXT NOT NULL CHECK (frequency IN ('weekly','monthly','yearly')),
    next_due TEXT NOT NULL,
    active INTEGER NOT NULL DEFAULT 1
  )''',
  '''
  CREATE TABLE investments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    asset_type TEXT NOT NULL CHECK (asset_type IN
      ('stock','mutual_fund','gold','crypto','real_estate','savings','retirement','other')),
    goal_id INTEGER REFERENCES goals(id) ON DELETE SET NULL,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE investment_transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    investment_id INTEGER NOT NULL REFERENCES investments(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('buy','sell','dividend')),
    amount_cents INTEGER NOT NULL,
    date TEXT NOT NULL
  )''',
  '''
  CREATE TABLE investment_valuations (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    investment_id INTEGER NOT NULL REFERENCES investments(id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    value_cents INTEGER NOT NULL,
    UNIQUE (investment_id, date)
  )''',
  '''
  CREATE TABLE liabilities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('loan','credit_card','mortgage','other')),
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE liability_balances (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    liability_id INTEGER NOT NULL REFERENCES liabilities(id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    balance_cents INTEGER NOT NULL,
    UNIQUE (liability_id, date)
  )''',
  '''
  CREATE TABLE time_entries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    area_id INTEGER REFERENCES life_areas(id),
    user_activity_id INTEGER REFERENCES user_activities(id) ON DELETE SET NULL,
    label TEXT,
    is_productive INTEGER NOT NULL DEFAULT 1,
    source TEXT NOT NULL DEFAULT 'manual' CHECK (source IN ('manual','timer','pomodoro','activity')),
    start_time TEXT NOT NULL,
    end_time TEXT,
    duration_min INTEGER
  )''',
  'CREATE INDEX idx_time_start ON time_entries(start_time)',
];
