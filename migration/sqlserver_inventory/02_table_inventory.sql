-- 02_table_inventory.sql  (SQL Server, read-only)
-- Per-table size, rows, compression, partitioning and index info.
-- Use this to decide: migrate / archive / retire, and what to load first.

SELECT
    s.name                                   AS schema_name,
    t.name                                   AS table_name,
    SUM(CASE WHEN i.index_id IN (0,1,5) THEN p.rows ELSE 0 END)  AS row_count,
    CAST(SUM(a.total_pages) * 8.0 / 1024 / 1024 AS DECIMAL(18,3)) AS total_gb,
    CAST(SUM(a.used_pages)  * 8.0 / 1024 / 1024 AS DECIMAL(18,3)) AS used_gb,
    MAX(CASE WHEN i.type_desc = 'CLUSTERED COLUMNSTORE' THEN 1 ELSE 0 END) AS has_columnstore,
    MAX(p.data_compression_desc)             AS compression,
    COUNT(DISTINCT p.partition_number)       AS partition_count,
    t.create_date,
    t.modify_date,
    -- last time anything read/wrote the table since last restart (NULL = never seen)
    MAX(u.last_user_seek)   AS last_seek,
    MAX(u.last_user_scan)   AS last_scan,
    MAX(u.last_user_update) AS last_update
FROM sys.tables t
JOIN sys.schemas s            ON s.schema_id = t.schema_id
JOIN sys.indexes i            ON i.object_id = t.object_id
JOIN sys.partitions p         ON p.object_id = i.object_id AND p.index_id = i.index_id
JOIN sys.allocation_units a   ON a.container_id = p.partition_id
LEFT JOIN sys.dm_db_index_usage_stats u
       ON u.object_id = t.object_id AND u.index_id = i.index_id AND u.database_id = DB_ID()
WHERE t.is_ms_shipped = 0
GROUP BY s.name, t.name, t.create_date, t.modify_date
ORDER BY total_gb DESC;

-- Top 50 largest tables only (quick view)
-- SELECT TOP 50 * FROM (<query above>) x ORDER BY total_gb DESC;
