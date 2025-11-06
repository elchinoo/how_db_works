CREATE USER charly WITH SUPERUSER PASSWORD 'qaz123';
DROP TABLE IF EXISTS demo_pessoas;

-- tabela
CREATE TABLE demo_pessoas (
    id          serial PRIMARY KEY,
    nome        text NOT NULL,
    email       text,
    status      text DEFAULT 'ativo',
    created_at  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE demo_pessoas OWNER TO charly;

-- Execute the python script data_populate.py
\! python3 data_populate.py

SELECT nome, count(*) as total FROM demo_pessoas GROUP BY nome ORDER BY total DESC LIMIT 10;


CREATE INDEX idx_demo_pessoas_nome ON demo_pessoas (nome);

CREATE INDEX idx_demo_pessoas_status_nome_createdat
    ON demo_pessoas (status, nome text_pattern_ops, created_at DESC);
