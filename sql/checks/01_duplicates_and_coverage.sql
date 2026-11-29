-- 1) transactions 완전 중복 행 수
SELECT
    (SELECT COUNT(*) FROM transactions) AS total_rows,
    (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM transactions) AS d) AS distinct_rows;

-- 2) transactions_v2 중 transactions와 완전히 같은 행 수
SELECT
    COUNT(*) AS v2_rows,
    COUNT(*) FILTER (
        WHERE EXISTS (
            SELECT 1
            FROM transactions AS t
            WHERE t.msno = v.msno
              AND t.payment_method_id = v.payment_method_id
              AND t.payment_plan_days = v.payment_plan_days
              AND t.plan_list_price = v.plan_list_price
              AND t.actual_amount_paid = v.actual_amount_paid
              AND t.is_auto_renew = v.is_auto_renew
              AND t.transaction_date = v.transaction_date
              AND t.membership_expire_date = v.membership_expire_date
              AND t.is_cancel = v.is_cancel
        )
    ) AS also_in_transactions
FROM transactions_v2 AS v;

-- 3) 이탈 라벨(train_v2) 사용자가 members, transactions에 있는지
SELECT
    COUNT(*) AS train_users,
    COUNT(*) FILTER (WHERE m.msno IS NOT NULL) AS in_members,
    COUNT(*) FILTER (
        WHERE EXISTS (SELECT 1 FROM transactions AS t WHERE t.msno = tr.msno)
    ) AS in_transactions
FROM train_v2 AS tr
LEFT JOIN members AS m ON m.msno = tr.msno;