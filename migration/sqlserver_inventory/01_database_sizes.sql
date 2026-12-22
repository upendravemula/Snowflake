-- 01_database_sizes.sql  (SQL Server, read-only)
-- Run on the SQL Server DW instance. Gives the overall footprint.

-- 1) Size per database (data + log), in GB
SELECT
    DB_NAME(database_id)                                         AS database_name,
    CAST(SUM(CASE WHEN type_desc = 'ROWS' THEN size END) * 8.0 / 1024 / 1024 AS DECIMAL(18,2)) AS data_gb,
    CAST(SUM(CASE WHEN type_desc = 'LOG'  THEN size END) * 8.0 / 1024 / 1024 AS DECIMAL(18,2)) AS log_gb
FROM sys.master_files
GROUP BY database_id
ORDER BY data_gb DESC;

-- 2) Object counts for the current database (run per database)
SELECT 'TABLES'      AS object_type, COUNT(*) AS cnt FROM sys.tables
UNION ALL SELECT 'VIEWS',        COUNT(*) FROM sys.views
UNION ALL SELECT 'PROCEDURES',   COUNT(*) FROM sys.procedures
UNION ALL SELECT 'FUNCTIONS',    COUNT(*) FROM sys.objects WHERE type IN ('FN','IF','TF')
UNION ALL SELECT 'TRIGGERS',     COUNT(*) FROM sys.triggers
UNION ALL SELECT 'SYNONYMS',     COUNT(*) FROM sys.synonyms
UNION ALL SELECT 'SCHEMAS',      COUNT(*) FROM sys.schemas WHERE schema_id > 4 AND schema_id < 16384;
