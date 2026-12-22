-- 05_workload_and_jobs.sql  (SQL Server, read-only)
-- Baselines for before/after comparison, plus ETL/job inventory.

-- 1) Top 50 most expensive queries by total elapsed time (plan cache; resets on restart)
SELECT TOP 50
    qs.execution_count,
    CAST(qs.total_elapsed_time / 1000000.0 AS DECIMAL(18,2))                    AS total_elapsed_sec,
    CAST(qs.total_elapsed_time / qs.execution_count / 1000000.0 AS DECIMAL(18,3)) AS avg_elapsed_sec,
    CAST(qs.total_worker_time / 1000000.0 AS DECIMAL(18,2))                      AS total_cpu_sec,
    qs.total_logical_reads,
    qs.total_physical_reads,
    qs.last_execution_time,
    SUBSTRING(st.text, (qs.statement_start_offset/2)+1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text)
          ELSE qs.statement_end_offset END - qs.statement_start_offset)/2)+1) AS query_text
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
ORDER BY qs.total_elapsed_time DESC;

-- 2) SQL Agent jobs (ETL schedules) and last outcome
SELECT
    j.name AS job_name,
    j.enabled,
    sch.name AS schedule_name,
    sch.freq_type, sch.freq_interval, sch.active_start_time,
    h.run_date AS last_run_date,
    h.run_duration AS last_run_duration_hhmmss,
    CASE h.run_status WHEN 0 THEN 'Failed' WHEN 1 THEN 'Succeeded' WHEN 2 THEN 'Retry'
                      WHEN 3 THEN 'Canceled' END AS last_status
FROM msdb.dbo.sysjobs j
LEFT JOIN msdb.dbo.sysjobschedules js ON js.job_id = j.job_id
LEFT JOIN msdb.dbo.sysschedules sch   ON sch.schedule_id = js.schedule_id
OUTER APPLY (
    SELECT TOP 1 run_date, run_duration, run_status
    FROM msdb.dbo.sysjobhistory
    WHERE job_id = j.job_id AND step_id = 0
    ORDER BY instance_id DESC
) h
ORDER BY j.name;

-- 3) SQL Agent job steps - shows which jobs call SSIS packages / procs
SELECT j.name AS job_name, s.step_id, s.step_name, s.subsystem, s.database_name, LEFT(s.command, 500) AS command_preview
FROM msdb.dbo.sysjobs j
JOIN msdb.dbo.sysjobsteps s ON s.job_id = j.job_id
ORDER BY j.name, s.step_id;

-- 4) SSIS catalog packages (if SSISDB is used)
-- SELECT f.name AS folder, p.name AS project, k.name AS package
-- FROM SSISDB.catalog.folders f
-- JOIN SSISDB.catalog.projects p ON p.folder_id = f.folder_id
-- JOIN SSISDB.catalog.packages k ON k.project_id = p.project_id;

-- 5) Linked servers
SELECT name, product, provider, data_source FROM sys.servers WHERE is_linked = 1;

-- 6) Security: logins / roles / members (to design Snowflake RBAC)
SELECT dp.name AS principal, dp.type_desc, r.name AS role_name
FROM sys.database_principals dp
LEFT JOIN sys.database_role_members rm ON rm.member_principal_id = dp.principal_id
LEFT JOIN sys.database_principals r    ON r.principal_id = rm.role_principal_id
WHERE dp.type IN ('S','U','G') AND dp.is_fixed_role = 0
ORDER BY dp.name;
