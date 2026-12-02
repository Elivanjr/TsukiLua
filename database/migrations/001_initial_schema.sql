-- 001_initial_schema.sql (SQLite)
-- Núcleo do domínio TsukiLua (especificação inicial, seção 8).
-- Chaves estrangeiras são ligadas por conexão (PRAGMA foreign_keys no driver).
-- A exclusividade de ciclo ativo (IN_PROGRESS ou ON_HOLD) é garantida na camada
-- de service, dentro de BEGIN IMMEDIATE.

CREATE TABLE schema_migrations (
  version    TEXT NOT NULL PRIMARY KEY,
  applied_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE media (
  id                 INTEGER PRIMARY KEY AUTOINCREMENT,
  title              TEXT    NOT NULL,
  original_title     TEXT    NULL,
  synopsis           TEXT    NULL,
  release_year       INTEGER NULL CHECK (release_year IS NULL OR release_year BETWEEN 1 AND 9999),
  media_type         TEXT    NOT NULL CHECK (media_type IN ('ANIME','MANGA','GAME','MOVIE','SERIES','BOOK')),
  subtype            TEXT    NULL,
  progress_unit      TEXT    NOT NULL CHECK (progress_unit IN ('EPISODE','CHAPTER','HOUR','ROUTE','FILM')),
  total_units        REAL    NULL CHECK (total_units IS NULL OR total_units >= 0),
  library_status     TEXT    NOT NULL DEFAULT 'PLANNED' CHECK (library_status IN ('PLANNED','IN_PROGRESS','ON_HOLD','DROPPED','COMPLETED')),
  priority           TEXT    NOT NULL DEFAULT 'NORMAL' CHECK (priority IN ('LOW','NORMAL','HIGH')),
  score              INTEGER NULL CHECK (score IS NULL OR score BETWEEN 0 AND 10),
  comments_markdown  TEXT    NULL,
  organizations_text TEXT    NULL,
  people_text        TEXT    NULL,
  cover_path         TEXT    NULL,
  first_completed_at TEXT    NULL,
  archived_at        TEXT    NULL
);
CREATE INDEX idx_media_title  ON media (title);
CREATE INDEX idx_media_status ON media (library_status);
CREATE INDEX idx_media_type   ON media (media_type);
CREATE INDEX idx_media_year   ON media (release_year);

CREATE TABLE consumption_cycle (
  id             INTEGER PRIMARY KEY AUTOINCREMENT,
  media_id       INTEGER NOT NULL REFERENCES media (id) ON UPDATE CASCADE ON DELETE RESTRICT,
  cycle_number   INTEGER NOT NULL,
  status         TEXT    NOT NULL CHECK (status IN ('IN_PROGRESS','ON_HOLD','DROPPED','COMPLETED')),
  progress_value REAL    NOT NULL DEFAULT 0 CHECK (progress_value >= 0),
  started_at     TEXT    NULL,
  finished_at    TEXT    NULL,
  UNIQUE (media_id, cycle_number)
);
CREATE INDEX idx_cycle_media_status ON consumption_cycle (media_id, status);

CREATE TABLE external_identifier (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  media_id    INTEGER NOT NULL REFERENCES media (id) ON UPDATE CASCADE ON DELETE RESTRICT,
  source      TEXT    NOT NULL CHECK (source IN ('MAL','ANILIST')),
  external_id TEXT    NOT NULL,
  UNIQUE (source, external_id)
);
CREATE INDEX idx_external_media ON external_identifier (media_id);

CREATE TABLE media_genre (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  media_id   INTEGER NOT NULL REFERENCES media (id) ON UPDATE CASCADE ON DELETE RESTRICT,
  genre_name TEXT    NOT NULL COLLATE NOCASE,
  source     TEXT    NOT NULL DEFAULT 'MANUAL',
  UNIQUE (media_id, genre_name, source)
);
CREATE INDEX idx_genre_name ON media_genre (genre_name);

CREATE TABLE tag (
  id   INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT    NOT NULL UNIQUE
);

CREATE TABLE media_tag (
  media_id INTEGER NOT NULL REFERENCES media (id) ON UPDATE CASCADE ON DELETE RESTRICT,
  tag_id   INTEGER NOT NULL REFERENCES tag (id) ON UPDATE CASCADE ON DELETE RESTRICT,
  PRIMARY KEY (media_id, tag_id)
);
CREATE INDEX idx_media_tag_tag ON media_tag (tag_id);

INSERT INTO schema_migrations (version) VALUES ('001_initial_schema');
