DROP TABLE IF EXISTS cohort_retention;
DROP TABLE IF EXISTS user_month_active;

-- 1) 사용자별 활성 월
CREATE TABLE user_month_active AS
WITH months AS (
    SELECT CAST(gs AS DATE) AS month_start
    FROM generate_series(
        TIMESTAMP '2015-01-01',
        TIMESTAMP '2017-03-01',
        INTERVAL '1 month'
    ) AS gs
)
SELECT DISTINCT
    e.msno,
    m.month_start
FROM sub_events AS e
JOIN months AS m
    ON e.transaction_date < m.month_start + INTERVAL '1 month'
   AND e.membership_expire_date >= m.month_start;

CREATE INDEX idx_uma_msno ON user_month_active (msno);
ANALYZE user_month_active;

-- 2) 코호트별 월 경과(offset) 유지율
CREATE TABLE cohort_retention AS
WITH first_month AS (
    SELECT msno, MIN(month_start) AS cohort_month
    FROM user_month_active
    GROUP BY msno
),
counts AS (
    SELECT
        f.cohort_month,
        (EXTRACT(YEAR FROM a.month_start) - EXTRACT(YEAR FROM f.cohort_month)) * 12
            + (EXTRACT(MONTH FROM a.month_start) - EXTRACT(MONTH FROM f.cohort_month)) AS month_offset,
        COUNT(*) AS active_users
    FROM user_month_active AS a
    JOIN first_month AS f ON f.msno = a.msno
    GROUP BY 1, 2
)
SELECT
    cohort_month,
    CAST(month_offset AS INTEGER) AS month_offset,
    active_users,
    FIRST_VALUE(active_users) OVER (
        PARTITION BY cohort_month
        ORDER BY month_offset
    ) AS cohort_size,
    ROUND(
        100.0 * active_users
        / FIRST_VALUE(active_users) OVER (
            PARTITION BY cohort_month
            ORDER BY month_offset
        ),
        1
    ) AS retention_pct
FROM counts;

-- 3) 확인용 요약
SELECT
    cohort_month,
    MAX(cohort_size) AS cohort_size,
    MAX(retention_pct) FILTER (WHERE month_offset = 1) AS m1,
    MAX(retention_pct) FILTER (WHERE month_offset = 3) AS m3,
    MAX(retention_pct) FILTER (WHERE month_offset = 6) AS m6,
    MAX(retention_pct) FILTER (WHERE month_offset = 12) AS m12
FROM cohort_retention
GROUP BY cohort_month
ORDER BY cohort_month;