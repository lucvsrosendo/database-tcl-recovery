-- =============================================================================
-- DESAFIO: Transações (TCL), Procedures com Controle de Erros e Backup/Recovery
-- Banco: ecommerce_transacoes
-- Autor: Script independente — executável do início ao fim sem dependências
-- =============================================================================

-- -----------------------------------------------------------------------------
-- PASSO 0: RECRIANDO O CENÁRIO (DDL e DML)
-- -----------------------------------------------------------------------------

DROP DATABASE IF EXISTS ecommerce_transacoes;
CREATE DATABASE ecommerce_transacoes
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE ecommerce_transacoes;

-- Tabela de clientes
CREATE TABLE Cliente (
    id_cliente   INT AUTO_INCREMENT PRIMARY KEY,
    nome         VARCHAR(100) NOT NULL,
    email        VARCHAR(150) NOT NULL UNIQUE,
    data_cadastro DATE NOT NULL DEFAULT (CURRENT_DATE)
) ENGINE=InnoDB;

-- Tabela de produtos (com controle de estoque)
CREATE TABLE Produto (
    id_produto   INT AUTO_INCREMENT PRIMARY KEY,
    nome         VARCHAR(100) NOT NULL,
    preco        DECIMAL(10, 2) NOT NULL CHECK (preco >= 0),
    estoque      INT NOT NULL DEFAULT 0 CHECK (estoque >= 0)
) ENGINE=InnoDB;

-- Tabela de pedidos (status e valor total)
CREATE TABLE Pedido (
    id_pedido    INT AUTO_INCREMENT PRIMARY KEY,
    id_cliente   INT NOT NULL,
    id_produto   INT NOT NULL,
    quantidade   INT NOT NULL CHECK (quantidade > 0),
    status       ENUM('PENDENTE', 'CONCLUIDO', 'CANCELADO') NOT NULL DEFAULT 'PENDENTE',
    valor_total  DECIMAL(10, 2) NOT NULL CHECK (valor_total >= 0),
    data_pedido  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_pedido_cliente FOREIGN KEY (id_cliente) REFERENCES Cliente(id_cliente),
    CONSTRAINT fk_pedido_produto FOREIGN KEY (id_produto) REFERENCES Produto(id_produto)
) ENGINE=InnoDB;

-- Dados fictícios para testes
INSERT INTO Cliente (nome, email) VALUES
    ('Ana Silva',      'ana.silva@email.com'),
    ('Bruno Costa',    'bruno.costa@email.com'),
    ('Carla Mendes',   'carla.mendes@email.com');

INSERT INTO Produto (nome, preco, estoque) VALUES
    ('Notebook Gamer', 4599.90, 10),
    ('Mouse Wireless',     89.90, 50),
    ('Teclado Mecânico',  349.90, 25);

INSERT INTO Pedido (id_cliente, id_produto, quantidade, status, valor_total) VALUES
    (1, 2, 2, 'CONCLUIDO', 179.80),
    (2, 3, 1, 'CONCLUIDO', 349.90);

-- -----------------------------------------------------------------------------
-- PASSO 1: TRANSAÇÕES SIMPLES (SEM PROCEDURE)
-- -----------------------------------------------------------------------------

-- Desabilita o autocommit: cada comando deixa de ser confirmado automaticamente
SET autocommit = 0;

START TRANSACTION;

-- Cliente Ana (id=1) compra 1 Notebook Gamer (id=1) — preço unitário 4599.90
INSERT INTO Pedido (id_cliente, id_produto, quantidade, status, valor_total)
VALUES (1, 1, 1, 'CONCLUIDO', 4599.90);

-- Atualiza o estoque do produto vendido
UPDATE Produto
SET estoque = estoque - 1
WHERE id_produto = 1;

-- Confirma as alterações da transação
COMMIT;

-- Reativa o autocommit para o comportamento padrão do MySQL
SET autocommit = 1;

-- Verificação rápida do resultado do Passo 1
SELECT 'Passo 1 — Pedido inserido e estoque atualizado' AS etapa;
SELECT * FROM Pedido WHERE id_cliente = 1 AND id_produto = 1;
SELECT id_produto, nome, estoque FROM Produto WHERE id_produto = 1;

-- -----------------------------------------------------------------------------
-- PASSO 2: TRANSAÇÃO COM PROCEDURE E SAVEPOINT
-- -----------------------------------------------------------------------------

DELIMITER $$

DROP PROCEDURE IF EXISTS RealizarVendaSegura$$

CREATE PROCEDURE RealizarVendaSegura(
    IN p_id_cliente  INT,
    IN p_id_produto  INT,
    IN p_quantidade  INT
)
BEGIN
    DECLARE v_preco        DECIMAL(10, 2);
    DECLARE v_estoque      INT;
    DECLARE v_valor_total  DECIMAL(10, 2);

    -- Handler: em qualquer erro SQL, desfaz a transação e encerra a procedure
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SELECT 'ERRO: Transação revertida. Venda não realizada.' AS resultado;
    END;

    -- Valida parâmetros de entrada
    IF p_quantidade <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade deve ser maior que zero.';
    END IF;

    START TRANSACTION;

    -- Busca preço e estoque atuais do produto
    SELECT preco, estoque
    INTO v_preco, v_estoque
    FROM Produto
    WHERE id_produto = p_id_produto
    FOR UPDATE;

    IF v_preco IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Produto não encontrado.';
    END IF;

    IF v_estoque < p_quantidade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estoque insuficiente para a venda.';
    END IF;

    SET v_valor_total = v_preco * p_quantidade;

    -- Insere o novo pedido
    INSERT INTO Pedido (id_cliente, id_produto, quantidade, status, valor_total)
    VALUES (p_id_cliente, p_id_produto, p_quantidade, 'CONCLUIDO', v_valor_total);

    -- Savepoint: ponto de retorno caso a atualização de estoque falhe
    SAVEPOINT apos_inserir_pedido;

    -- Atualiza o estoque (dispara erro se estoque ficar negativo)
    UPDATE Produto
    SET estoque = estoque - p_quantidade
    WHERE id_produto = p_id_produto;

    COMMIT;

    SELECT CONCAT(
        'SUCESSO: Venda realizada. Pedido #', LAST_INSERT_ID(),
        ' — Valor total: R$ ', FORMAT(v_valor_total, 2)
    ) AS resultado;
END$$

DELIMITER ;

-- Teste com dados válidos: Carla (id=3) compra 3 Mouses Wireless (id=2)
CALL RealizarVendaSegura(3, 2, 3);

-- Verificação do resultado do Passo 2
SELECT 'Passo 2 — Resultado da procedure RealizarVendaSegura' AS etapa;
SELECT p.id_pedido, c.nome AS cliente, pr.nome AS produto,
       p.quantidade, p.status, p.valor_total
FROM Pedido p
JOIN Cliente c ON c.id_cliente = p.id_cliente
JOIN Produto pr ON pr.id_produto = p.id_produto
ORDER BY p.id_pedido;

SELECT id_produto, nome, estoque FROM Produto ORDER BY id_produto;

-- Teste opcional: tentativa com estoque insuficiente (deve reverter)
-- CALL RealizarVendaSegura(1, 1, 999);
