# E-commerce Transações — MySQL

Script SQL independente para o desafio de **Transações (TCL)**, **Stored Procedures com controle de erros** e **Backup/Recovery**.

## Como executar

```bash
mysql -u root -p < ecommerce_transacoes.sql
```

Ou, dentro do cliente MySQL:

```sql
SOURCE C:/Tech/sql5/ecommerce_transacoes.sql;
```

---

## Lógica das transações

### Parte 1 — Transação simples (sem procedure)

O script desliga o autocommit (`SET autocommit = 0`), abre uma transação com `START TRANSACTION` e executa duas operações que precisam ser atômicas:

1. **INSERT** de um novo pedido (cliente compra um produto).
2. **UPDATE** do estoque do produto, subtraindo a quantidade vendida.

Se ambas as operações forem bem-sucedidas, o `COMMIT` grava tudo de uma vez. Se algo falhar antes do commit, nada é persistido. Ao final, o autocommit é reativado (`SET autocommit = 1`).

### Parte 2 — Procedure `RealizarVendaSegura` com savepoint

A stored procedure encapsula a lógica de venda com tratamento de erros:

1. **`DECLARE EXIT HANDLER FOR SQLEXCEPTION`**: em qualquer erro SQL, executa `ROLLBACK` e encerra a procedure.
2. **`START TRANSACTION`**: inicia a transação dentro da procedure.
3. Valida estoque e calcula o valor total antes de modificar dados.
4. **INSERT** do pedido.
5. **`SAVEPOINT apos_inserir_pedido`**: marca um ponto de retorno intermediário (útil se precisarmos fazer `ROLLBACK TO SAVEPOINT` em cenários parciais).
6. **UPDATE** do estoque.
7. **`COMMIT`** se tudo correr bem.

O `CALL RealizarVendaSegura(3, 2, 3)` no final do script testa uma venda válida (Carla compra 3 mouses).

---

## Backup com mysqldump

Exporte o banco **com rotinas, triggers e eventos** para um arquivo `.sql`:

```bash
mysqldump -u root -p ^
  --routines ^
  --triggers ^
  --events ^
  --single-transaction ^
  --databases ecommerce_transacoes ^
  > backup_ecommerce_transacoes.sql
```

**Linux/macOS** (use `\` em vez de `^`):

```bash
mysqldump -u root -p \
  --routines \
  --triggers \
  --events \
  --single-transaction \
  --databases ecommerce_transacoes \
  > backup_ecommerce_transacoes.sql
```

| Flag | Função |
|------|--------|
| `--routines` | Exporta stored procedures e functions |
| `--triggers` | Exporta triggers das tabelas |
| `--events` | Exporta eventos agendados (Event Scheduler) |
| `--single-transaction` | Snapshot consistente sem bloquear tabelas InnoDB |
| `--databases` | Inclui `CREATE DATABASE` e `USE` no dump |

---

## Recovery (restauração)

Para restaurar o backup em um servidor MySQL (banco vazio ou inexistente):

```bash
mysql -u root -p < backup_ecommerce_transacoes.sql
```

O dump gerado com `--databases` já contém o `CREATE DATABASE ecommerce_transacoes`, então a restauração recria o banco, as tabelas, os dados e a procedure `RealizarVendaSegura` automaticamente.

### Restaurar em banco com nome diferente (opcional)

Se quiser restaurar manualmente em outro banco:

```bash
mysql -u root -p -e "CREATE DATABASE ecommerce_restaurado CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -u root -p ecommerce_restaurado < backup_ecommerce_transacoes.sql
```

---

## Estrutura do projeto

| Arquivo | Descrição |
|---------|-----------|
| `ecommerce_transacoes.sql` | Script completo: DDL, DML, transações, procedure e testes |
| `README.md` | Documentação e comandos de backup/recovery |
