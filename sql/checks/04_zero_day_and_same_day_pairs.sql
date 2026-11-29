-- 1) 기간 0일 · 비취소 거래의 정체
SELECT
    is_auto_renew,
    plan_list_price,
    actual_amount_paid,
    COUNT(*) AS n_rows,
    ROUND(AVG(membership_expire_date - transaction_date), 1) AS avg_days_to_expire
FROM transactions_all
WHERE payment_plan_days = 0
  AND is_cancel = 0
GROUP BY 1, 2, 3
ORDER BY n_rows DESC
LIMIT 10;

-- 2) v2 과거 거래와 transactions의 같은 날 거래: 어떤 값이 다른지
SELECT
    COUNT(*) AS pairs,
    COUNT(*) FILTER (WHERE t.membership_expire_date <> v.membership_expire_date) AS diff_expire,
    COUNT(*) FILTER (WHERE t.actual_amount_paid <> v.actual_amount_paid) AS diff_paid,
    COUNT(*) FILTER (WHERE t.payment_plan_days <> v.payment_plan_days) AS diff_days,
    COUNT(*) FILTER (WHERE t.is_cancel <> v.is_cancel) AS diff_cancel
FROM transactions_v2 AS v
JOIN transactions AS t
    ON t.msno = v.msno
   AND t.transaction_date = v.transaction_date
WHERE v.transaction_date < DATE '2017-03-01';

-- 3) 같은 날 거래 샘플 10건
SELECT
    LEFT(v.msno, 8) AS user_id,
    v.transaction_date,
    t.payment_plan_days AS t_days,
    v.payment_plan_days AS v_days,
    t.actual_amount_paid AS t_paid,
    v.actual_amount_paid AS v_paid,
    t.membership_expire_date AS t_expire,
    v.membership_expire_date AS v_expire,
    t.is_cancel AS t_cancel,
    v.is_cancel AS v_cancel
FROM transactions_v2 AS v
JOIN transactions AS t
    ON t.msno = v.msno
   AND t.transaction_date = v.transaction_date
WHERE v.transaction_date < DATE '2017-03-01'
LIMIT 10;