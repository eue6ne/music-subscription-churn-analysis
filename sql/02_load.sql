\copy members FROM 'data/sample/members_v3.csv' WITH (FORMAT csv, HEADER true)
\copy transactions FROM 'data/sample/transactions.csv' WITH (FORMAT csv, HEADER true)
\copy transactions_v2 FROM 'data/sample/transactions_v2.csv' WITH (FORMAT csv, HEADER true)
\copy train_v2 FROM 'data/sample/train_v2.csv' WITH (FORMAT csv, HEADER true)

CREATE INDEX idx_transactions_msno ON transactions (msno);
CREATE INDEX idx_transactions_v2_msno ON transactions_v2 (msno);
CREATE INDEX idx_train_v2_msno ON train_v2 (msno);

ANALYZE;