-- PostgreSQL настроен с shared_preload_libraries = 'pg_stat_statements'.
-- Полный доступ к текстам чужих запросов имеет владелец стенда или pg_read_all_stats.
SELECT queryid, calls, round(total_exec_time::numeric, 2) AS total_ms,
       round(mean_exec_time::numeric, 2) AS mean_ms, rows, left(query, 200) AS query
FROM pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY calls DESC LIMIT 10;

SELECT queryid, calls, round(total_exec_time::numeric, 2) AS total_ms,
       round(mean_exec_time::numeric, 2) AS mean_ms, shared_blks_hit, shared_blks_read, temp_blks_written
FROM pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY total_exec_time DESC LIMIT 10;

SELECT relname, seq_scan, idx_scan, n_live_tup, n_dead_tup, last_analyze
FROM pg_stat_user_tables WHERE schemaname = 'market' ORDER BY relname;

SELECT relname, indexrelname, idx_scan, idx_tup_read, idx_tup_fetch,
       pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes WHERE schemaname = 'market' ORDER BY idx_scan DESC;

SELECT relname, pg_size_pretty(pg_table_size(relid)) AS table_size,
       pg_size_pretty(pg_indexes_size(relid)) AS indexes,
       pg_size_pretty(pg_total_relation_size(relid)) AS total
FROM pg_stat_user_tables WHERE schemaname IN ('market','control','reporting')
ORDER BY pg_total_relation_size(relid) DESC;
