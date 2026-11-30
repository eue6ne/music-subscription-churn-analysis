DROP TABLE IF EXISTS cohort_retention_by_entry;

CREATE TABLE cohort_retention_by_entry AS
WITH entry AS (
    SELECT
        msno,
        CASE WHEN MAX(actual_amount_paid) = 0 THEN 'free_first' ELSE 'paid_first' END AS entry_type
    FROM (
        SELECT
            msno,
            actual_amount_paid,
            transaction_date,
            MIN(transaction_date) OVER (PARTITION BY msno) AS first_date
        FROM sub_events
    ) AS s
    WHERE transaction_date = first_date
    GROUP BY msno
),
first_month AS (
    SELECT msno, MIN(month_start) AS cohort_month
    FROM user_month_active
    GROUP BY msno
),
counts AS (
    SELECT
        f.cohort_month,
        en.entry_type,
        CAST(
            (EXTRACT(YEAR FROM a.month_start) - EXTRACT(YEAR FROM f.cohort_month)) * 12
            + (EXTRACT(MONTH FROM a.month_start) - EXTRACT(MONTH FROM f.cohort_month))
            AS INTEGER
        ) AS month_offset,
        COUNT(*) AS active_users
    FROM user_month_active AS a
    JOIN first_month AS f ON f.msno = a.msno
    JOIN entry AS en ON en.msno = a.msno
    GROUP BY 1, 2, 3
)
SELECT
    cohort_month,
    entry_type,
    month_offset,
    active_users,
    FIRST_VALUE(active_users) OVER (
        PARTITION BY cohort_month, entry_type
        ORDER BY month_offset
    ) AS cohort_size,
    ROUND(
        100.0 * active_users
        / FIRST_VALUE(active_users) OVER (
            PARTITION BY cohort_month, entry_type
            ORDER BY month_offset
        ),
        1
    ) AS retention_pct
FROM counts;

-- 확인: 2016년 이후 코호트의 진입 유형별 인원과 M1·M3 유지율
SELECT
    cohort_month,
    entry_type,
    MAX(cohort_size) AS cohort_size,
    MAX(retention_pct) FILTER (WHERE month_offset = 1) AS m1,
    MAX(retention_pct) FILTER (WHERE month_offset = 3) AS m3
FROM cohort_retention_by_entry
WHERE cohort_month >= DATE '2016-01-01'
GROUP BY cohort_month, entry_type
ORDER BY cohort_month, entry_type;