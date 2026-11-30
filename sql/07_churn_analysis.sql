DROP TABLE IF EXISTS churn_by_factor;
DROP TABLE IF EXISTS churn_features;

-- 1) 사용자별 첫 구독 구간의 특성과 결과 (2016-01 이후 신규 사용자)
CREATE TABLE churn_features AS
WITH first_spell AS (
    SELECT msno, spell_start, spell_end, churn_status
    FROM sub_spells_labeled
    WHERE spell_no = 1
      AND spell_start >= DATE '2016-01-01'
),
first_txn AS (
    SELECT DISTINCT ON (t.msno)
        t.msno,
        t.payment_method_id,
        t.actual_amount_paid,
        t.is_auto_renew,
        t.membership_expire_date - t.transaction_date AS first_plan_days,
        MAX(t.membership_expire_date) OVER (PARTITION BY t.msno) AS first_day_expire
    FROM transactions_all AS t
    JOIN first_spell AS fs ON fs.msno = t.msno
    WHERE t.is_cancel = 0
      AND t.transaction_date = fs.spell_start
    ORDER BY t.msno, t.actual_amount_paid DESC, t.membership_expire_date DESC
),
cancel_flag AS (
    SELECT DISTINCT fs.msno
    FROM first_spell AS fs
    JOIN transactions_all AS c ON c.msno = fs.msno
    WHERE c.is_cancel = 1
      AND c.transaction_date BETWEEN fs.spell_start AND fs.spell_end
)
SELECT
    fs.msno,
    fs.spell_start,
    fs.spell_end,
    CASE WHEN fs.churn_status = 'censored' THEN 0 ELSE 1 END AS event,
    GREATEST(
        (CASE
            WHEN fs.churn_status = 'censored' THEN LEAST(fs.spell_end, DATE '2017-03-31')
            ELSE fs.spell_end
        END) - fs.spell_start,
        1
    ) AS duration_days,
    CASE
        WHEN ft.first_day_expire + 30 > DATE '2017-03-31' THEN NULL
        WHEN fs.spell_end <= ft.first_day_expire THEN 1
        ELSE 0
    END AS first_renewal_churn,
    CASE WHEN ft.actual_amount_paid = 0 THEN 'free_first' ELSE 'paid_first' END AS entry_type,
    ft.payment_method_id,
    ft.is_auto_renew,
    ft.first_plan_days,
    CASE WHEN cf.msno IS NOT NULL THEN 1 ELSE 0 END AS had_cancel,
    m.registered_via,
    m.gender,
    CASE WHEN m.bd BETWEEN 10 AND 80 THEN m.bd END AS age
FROM first_spell AS fs
JOIN first_txn AS ft ON ft.msno = fs.msno
LEFT JOIN cancel_flag AS cf ON cf.msno = fs.msno
LEFT JOIN members AS m ON m.msno = fs.msno;

-- 2) 요인별 첫 갱신 이탈률 (진입 유형만 전체 대상, 나머지는 유료 시작 사용자)
CREATE TABLE churn_by_factor AS
WITH paid AS (
    SELECT
        *,
        CASE
            WHEN first_plan_days <= 7 THEN '1) 7d or less'
            WHEN first_plan_days <= 31 THEN '2) 8-31d'
            ELSE '3) 32d or more'
        END AS plan_len_group,
        CASE
            WHEN age IS NULL THEN 'unknown'
            WHEN age < 20 THEN 'under 20'
            WHEN age < 30 THEN '20s'
            WHEN age < 40 THEN '30s'
            ELSE '40+'
        END AS age_group
    FROM churn_features
    WHERE first_renewal_churn IS NOT NULL
      AND entry_type = 'paid_first'
),
unioned AS (
    SELECT 'entry_type' AS factor, entry_type AS level, COUNT(*) AS n_users,
           100.0 * AVG(first_renewal_churn) AS churn_pct
    FROM churn_features
    WHERE first_renewal_churn IS NOT NULL
    GROUP BY entry_type
    UNION ALL
    SELECT 'is_auto_renew', CAST(is_auto_renew AS TEXT), COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY is_auto_renew
    UNION ALL
    SELECT 'plan_len_group', plan_len_group, COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY plan_len_group
    UNION ALL
    SELECT 'payment_method_id', CAST(payment_method_id AS TEXT), COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY payment_method_id
    UNION ALL
    SELECT 'registered_via', COALESCE(CAST(registered_via AS TEXT), 'unknown'), COUNT(*),
           100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY registered_via
    UNION ALL
    SELECT 'age_group', age_group, COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY age_group
    UNION ALL
    SELECT 'gender', COALESCE(gender, 'unknown'), COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY gender
    UNION ALL
    SELECT 'had_cancel', CAST(had_cancel AS TEXT), COUNT(*), 100.0 * AVG(first_renewal_churn)
    FROM paid GROUP BY had_cancel
)
SELECT factor, level, n_users, ROUND(churn_pct, 1) AS churn_pct
FROM unioned
WHERE n_users >= 100;

-- 3) 확인용 출력
SELECT
    COUNT(*) AS n_users,
    COUNT(*) FILTER (WHERE entry_type = 'free_first') AS free_first,
    COUNT(*) FILTER (WHERE first_renewal_churn IS NOT NULL) AS observable,
    ROUND(100.0 * AVG(event), 1) AS event_pct,
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY CAST(duration_days AS DOUBLE PRECISION)
    ) AS median_duration_days
FROM churn_features;

SELECT factor, level, n_users, churn_pct
FROM churn_by_factor
ORDER BY factor, level;