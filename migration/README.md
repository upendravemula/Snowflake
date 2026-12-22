# SQL Server DW to Snowflake migration kit

Source: SQL Server data warehouse, about 50 TB. Target: Snowflake on AWS. BI: Power BI.

> **Status: none of these scripts has been run.** They were written without access to your SQL Server or Snowflake. Try each one on a small schema first and expect small fixes.

## Order of use

| Step | Folder / file | Run on | Purpose |
|---|---|---|---|
| 1 | `sqlserver_inventory/01..05` | SQL Server | Sizes, tables, columns and type mapping, code complexity, workload baselines, jobs |
| 2 | `snowflake_setup/01_roles_and_users.sql` | Snowflake (SECURITYADMIN) | RBAC roles and service users |
| 3 | `snowflake_setup/02_warehouses_and_monitors.sql` | Snowflake (ACCOUNTADMIN) | Warehouses and resource monitors |
| 4 | `snowflake_setup/03_databases_and_schemas.sql` | Snowflake (SYSADMIN) | RAW, STG, CORE, MART, MIG databases and grants |
| 5 | `snowflake_setup/04_aws_s3_stage_and_load.sql` | Snowflake + AWS | S3 integration, stage, `COPY INTO` template |
| 6 | `reconciliation/sqlserver/01_source_metrics.sql` | SQL Server | Source row counts and column aggregates |
| 7 | `reconciliation/snowflake/01..03` | Snowflake | Metric tables, target procedure, compare views |
| 8 | `reconciliation/04_row_level_hash_template.sql` | Both | Row-level hash check for tables that mismatch |

Placeholders to replace before running: the `TODO` lines in `04_aws_s3_stage_and_load.sql`, the credit quotas in `02_warehouses_and_monitors.sql`, and the example schema names in `03_databases_and_schemas.sql`.

## Sizing: what to migrate first

| Stage | Size (source) | Goal |
|---|---|---|
| Proof of concept | 10–50 GB (3–5 tables, including your largest fact table's first 1–2 months) | Prove the export, S3 and `COPY INTO` path, type mapping and reconciliation |
| Pilot subject area | 0.5–2 TB (about 1–4% of 50 TB) | Run the full cycle: DDL, load, incremental or CDC, transforms, Power BI, sign-off |
| Production waves | 5–10 TB each (about 5–8 waves) | Repeat the proven pattern. Group by subject area and dependency, not by size |

Notes:
- **Expected Snowflake storage:** about 10–17 TB compressed. Time Travel and Fail-safe add to that on high-churn tables.
- **Transfer time:** 1 Gbps moves at most about 10 TB per day, and in practice 2–3 times slower. Export compressed Parquet, which will be 10–15 TB rather than 50 TB. Use AWS DataSync or Direct Connect. For slow links, consider AWS Snowball.
- **File sizing:** aim for 100–250 MB compressed files and one folder per table. Load speed depends on file count more than on warehouse size.
- **Archive first:** move cold history (for example, more than 7 years old or unused tables) to S3 or drop it before migrating. This is often the cheapest way to cut the 50 TB.

## Power BI notes

- Use a dedicated service user (`SVC_POWERBI`, role `DWH_POWERBI`) and warehouse `BI_WH`. Don't use personal logins in the gateway.
- Point Power BI at `DWH_MART` only, not at RAW or CORE.
- Prefer **Import** mode with scheduled refresh for most reports, and keep DirectQuery for the few that need live data. DirectQuery against a large warehouse keeps `BI_WH` running and costs credits.
- Use the Snowflake connector in Power BI Desktop and the on-premises gateway or VNet gateway for the service.
- Repointing reports is usually the longest part of cutover. List every report in Phase 1.

## Reconciliation flow

1. Freeze the source, or take a snapshot or replica at the same cut-off as the Snowflake load.
2. Run `sqlserver/01_source_metrics.sql` and save result set 1 as CSV.
3. Load the CSV into `SOURCE_METRICS` with a run id (see `snowflake/01_recon_tables.sql`).
4. Run `CALL SP_COMPUTE_TARGET_METRICS('<run id>', 'DWH_RAW', '<schema>', '%')`.
5. Query `V_RECON_RUN_SUMMARY` and `V_RECON_TABLE_SUMMARY`. Investigate every `FAIL` and `RUN_ERRORS` row.
6. For critical tables, run the row-level hash template.

Known limits:
- Strings are compared by `LEN`, which counts UTF-16 units in SQL Server and code points in Snowflake. Emoji and other surrogate-pair characters can give false mismatches.
- The `DECIMAL(38,4)` cast can overflow for extreme `float` values. Those tables are logged as errors, not skipped silently.
- `datetimeoffset`, `time`, `xml`, binary and spatial columns get a NULL count only.
