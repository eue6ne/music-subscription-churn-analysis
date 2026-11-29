-- 1) 만료일 이상치 점검
SELECT
    COUNT(*) AS n_events,
    COUNT(*) FILTER (WHERE membership_expire_date > DATE '2018-12-31') AS expire_after_2018,
    COUNT(*) FILTER (WHERE membership_expire_date - transaction_date > 365) AS over_1year,
    MAX(membership_expire_date - transaction_date) AS max_days,
    PERCENTILE_CONT(0.99) WITHIN GROUP (
        ORDER BY CAST(membership_expire_date - transaction_date AS DOUBLE PRECISION)
    ) AS p99_days
FROM sub_events;

-- 2) train_v2 사용자의 마지막 만료월별 인원과 라벨 이탈률
SELECT
    CAST(DATE_TRUNC('month', last_expire) AS DATE) AS expire_month,
    COUNT(*) AS n_users,
    ROUND(100.0 * AVG(is_churn), 1) AS churn_pct
FROM (
    SELECT tr.msno, tr.is_churn, MAX(t.membership_expire_date) AS last_expire
    FROM train_v2 AS tr
    JOIN transactions_all AS t ON t.msno = tr.msno
    GROUP BY tr.msno, tr.is_churn
) AS x
WHERE last_expire BETWEEN DATE '2016-10-01' AND DATE '2017-08-31'
GROUP BY 1
ORDER BY 1;