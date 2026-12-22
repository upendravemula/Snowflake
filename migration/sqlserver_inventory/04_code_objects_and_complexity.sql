-- 04_code_objects_and_complexity.sql  (SQL Server, read-only)
-- Finds stored procs / views / functions / triggers and flags T-SQL features
-- that need rewriting for Snowflake. Higher complexity_score = more rewrite effort.

SELECT
    s.name  AS schema_name,
    o.name  AS object_name,
    o.type_desc,
    LEN(m.definition) AS code_length,
    (CASE WHEN m.definition LIKE '%CURSOR%'          THEN 1 ELSE 0 END) AS uses_cursor,
    (CASE WHEN m.definition LIKE '%#%'               THEN 1 ELSE 0 END) AS uses_temp_tables,
    (CASE WHEN m.definition LIKE '%sp_executesql%' OR m.definition LIKE '%EXEC(%' OR m.definition LIKE '%EXEC (%' THEN 1 ELSE 0 END) AS uses_dynamic_sql,
    (CASE WHEN m.definition LIKE '%MERGE %'          THEN 1 ELSE 0 END) AS uses_merge,
    (CASE WHEN m.definition LIKE '%@@ROWCOUNT%' OR m.definition LIKE '%@@IDENTITY%' OR m.definition LIKE '%SCOPE_IDENTITY%' THEN 1 ELSE 0 END) AS uses_sysvars,
    (CASE WHEN m.definition LIKE '%TRY%CATCH%'       THEN 1 ELSE 0 END) AS uses_try_catch,
    (CASE WHEN m.definition LIKE '%BEGIN TRAN%'      THEN 1 ELSE 0 END) AS uses_transactions,
    (CASE WHEN m.definition LIKE '%PIVOT%' OR m.definition LIKE '%UNPIVOT%' THEN 1 ELSE 0 END) AS uses_pivot,
    (CASE WHEN m.definition LIKE '%OPENQUERY%' OR m.definition LIKE '%OPENROWSET%' OR m.definition LIKE '%xp_cmdshell%' THEN 1 ELSE 0 END) AS uses_external,
    (CASE WHEN m.definition LIKE '%WHILE%'           THEN 1 ELSE 0 END) AS uses_loops,
    (CASE WHEN m.definition LIKE '%CROSS APPLY%' OR m.definition LIKE '%OUTER APPLY%' THEN 1 ELSE 0 END) AS uses_apply,
    (CASE WHEN m.definition LIKE '%NOLOCK%'          THEN 1 ELSE 0 END) AS uses_nolock_hints,
    -- crude score: weighted sum of the flags above
    (CASE WHEN m.definition LIKE '%CURSOR%' THEN 3 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%sp_executesql%' OR m.definition LIKE '%EXEC(%' THEN 3 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%OPENQUERY%' OR m.definition LIKE '%OPENROWSET%' OR m.definition LIKE '%xp_cmdshell%' THEN 5 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%#%' THEN 2 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%MERGE %' THEN 1 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%WHILE%' THEN 2 ELSE 0 END)
  + (CASE WHEN m.definition LIKE '%BEGIN TRAN%' THEN 1 ELSE 0 END)
  + (CASE WHEN LEN(m.definition) > 10000 THEN 3 WHEN LEN(m.definition) > 3000 THEN 1 ELSE 0 END) AS complexity_score
FROM sys.sql_modules m
JOIN sys.objects o ON o.object_id = m.object_id
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE o.is_ms_shipped = 0
ORDER BY complexity_score DESC, code_length DESC;

-- Cross-database / linked-server references (migration blockers)
SELECT DISTINCT
    OBJECT_SCHEMA_NAME(d.referencing_id) AS referencing_schema,
    OBJECT_NAME(d.referencing_id)        AS referencing_object,
    d.referenced_server_name,
    d.referenced_database_name,
    d.referenced_schema_name,
    d.referenced_entity_name
FROM sys.sql_expression_dependencies d
WHERE d.referenced_server_name IS NOT NULL
   OR (d.referenced_database_name IS NOT NULL AND d.referenced_database_name <> DB_NAME());
