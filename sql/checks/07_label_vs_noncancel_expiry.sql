SELECT
    CAST(DATE_TRUNC('month', last_expire) AS DATE) AS expire_month,
    COUNT(*) AS n_users,
    ROUND(100.0 * AVG(is_churn), 1) AS churn_pct
FROM (
    SELECT tr.msno, tr.is_churn, MAX(e.membership_expire_date) AS last_expire
    FROM train_v2 AS tr
    JOIN sub_events AS e ON e.msno = tr.msno
    GROUP BY tr.msno, tr.is_churn
) AS x
WHERE last_expire BETWEEN DATE '2017-01-01' AND DATE '2017-08-31'
GROUP BY 1
ORDER BY 1;