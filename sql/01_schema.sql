DROP TABLE IF EXISTS members, transactions, transactions_v2, train_v2;

CREATE TABLE members (
    msno TEXT PRIMARY KEY,
    city INTEGER,
    bd INTEGER,
    gender TEXT,
    registered_via INTEGER,
    registration_init_time DATE
);

CREATE TABLE transactions (
    msno TEXT,
    payment_method_id INTEGER,
    payment_plan_days INTEGER,
    plan_list_price INTEGER,
    actual_amount_paid INTEGER,
    is_auto_renew SMALLINT,
    transaction_date DATE,
    membership_expire_date DATE,
    is_cancel SMALLINT
);

CREATE TABLE transactions_v2 (LIKE transactions);

CREATE TABLE train_v2 (
    msno TEXT,
    is_churn SMALLINT
);