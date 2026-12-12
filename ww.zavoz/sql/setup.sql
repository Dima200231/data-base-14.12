\set ON_ERROR_STOP on
BEGIN;
\ir schema.sql
\ir triggers_functions.sql
\ir views.sql
\ir roles.sql
\ir indexes.sql
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
COMMIT;
