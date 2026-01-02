-- ============================================================
-- Materialized View: workflow_job_run_times
--
-- Purpose:
--   Provide job-level execution metrics for Lakeflow workflows,
--   including:
--     - Total job duration
--     - Time spent waiting for a cluster
--     - Actual execution time (duration minus wait time)
--
-- Data Sources:
--   - system.lakeflow.jobs
--   - system.lakeflow.job_run_timeline
--   - system.lakeflow.job_task_run_timeline
--
-- Notes:
--   - ORDER BY is intentionally omitted (not meaningful in MVs)
--   - Explicit column selection is used for performance and clarity
-- ============================================================

CREATE OR REPLACE MATERIALIZED VIEW workflow_job_run_times AS

-- ------------------------------------------------------------
-- Job metadata (job_id → job name)
-- ------------------------------------------------------------
WITH job_metadata AS (
    SELECT DISTINCT
        job_id,
        name
    FROM system.lakeflow.jobs
),

-- ------------------------------------------------------------
-- Job run-level timing information
-- ------------------------------------------------------------
job_runs AS (
    SELECT
        job_id,
        run_id,
        period_start_time,
        period_end_time,
        TIMESTAMPDIFF(
            SECOND,
            period_start_time,
            period_end_time
        ) AS job_duration_sec
    FROM system.lakeflow.job_run_timeline
),

-- ------------------------------------------------------------
-- Aggregate cluster setup / waiting time per job run
-- ------------------------------------------------------------
job_cluster_wait_times AS (
    SELECT
        m.name,
        t.job_id,
        t.job_run_id,
        MAX(t.setup_duration_seconds) AS total_waiting_for_cluster_seconds
    FROM system.lakeflow.job_task_run_timeline t
    JOIN job_metadata m
        ON t.job_id = m.job_id
    GROUP BY
        m.name,
        t.job_id,
        t.job_run_id
)

-- ------------------------------------------------------------
-- Final job execution metrics
-- ------------------------------------------------------------
SELECT
    wt.name,
    jr.job_id,
    jr.run_id,
    jr.period_start_time,
    jr.period_end_time,
    jr.job_duration_sec,
    wt.total_waiting_for_cluster_seconds,
    jr.job_duration_sec
        - wt.total_waiting_for_cluster_seconds AS total_execution_seconds
FROM job_runs jr
JOIN job_cluster_wait_times wt
    ON jr.job_id = wt.job_id
   AND jr.run_id = wt.job_run_id;
