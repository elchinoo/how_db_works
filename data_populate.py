import random
import psycopg2
from datetime import datetime, timedelta

# Configurações de conexão
conn = psycopg2.connect(
    host="localhost",
    dbname="test",
    user="charly",
    password="qaz123"
)
cur = conn.cursor()

# Listas de nomes e sobrenomes (30 de cada)
nomes = [
    "Ana","Bruno","Carlos","Daniela","Eduardo","Fernanda","Gabriel","Helena","Igor","Juliana",
    "Karen","Leonardo","Mariana","Natalia","Otávio","Paula","Rafael","Sara","Tiago","Ursula",
    "Vinicius","William","Yasmin","Zilda","Lucas","Pedro","João","Lívia","Bianca","Rodrigo"
]

sobrenomes = [
    "Souza","Almeida","Silva","Castro","Pereira","Gomes","Rocha","Martins","Fernandes","Costa",
    "Ribeiro","Santos","Oliveira","Mendes","Barbosa","Freitas","Teixeira","Nogueira","Carvalho","Andrade",
    "Moreira","Dias","Araujo","Ramos","Henrique","Victor","Cardoso","Assis","Rezende","Lopes"
]

# Garante que temos 900 combinações únicas
combinacoes = [f"{n} {s}" for n in nomes for s in sobrenomes]
random.shuffle(combinacoes)

# Se precisar de 1000, repete 100 extras
nomes_final = (combinacoes * ((1000 // len(combinacoes)) + 1))[:1000]
random.shuffle(nomes_final)

# Gera e insere 1000 registros
agora = datetime.now()
for i, nome in enumerate(nomes_final, start=1):
    email = f"user{i:04}@example.com"
    status = "inativo" if random.random() < 0.1 else "ativo"
    created_at = agora - timedelta(days=random.randint(0, 30))
    cur.execute(
        """
        INSERT INTO demo_pessoas (nome, email, status, created_at)
        VALUES (%s, %s, %s, %s)
        """,
        (nome, email, status, created_at)
    )

conn.commit()
cur.close()
conn.close()

print("✅ Tabela populada com 1000 registros aleatórios!")
