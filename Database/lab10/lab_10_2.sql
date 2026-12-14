-- Лабораторная №10, сессия B: подготовка и изменение данных
-- [PREPARE] Один раз, пока в обоих окнах нет открытых транзакций.
USE master;
GO
SET LOCK_TIMEOUT 30000;
IF DB_ID(N'iu9-lab10') IS NULL EXEC(N'CREATE DATABASE [iu9-lab10]');
GO
IF (SELECT is_read_committed_snapshot_on FROM sys.databases WHERE name=N'iu9-lab10')=1
    ALTER DATABASE [iu9-lab10] SET READ_COMMITTED_SNAPSHOT OFF;
ALTER DATABASE [iu9-lab10] SET ALLOW_SNAPSHOT_ISOLATION ON;
GO
USE [iu9-lab10];
GO
DROP TABLE IF EXISTS dbo.Accounts;
CREATE TABLE dbo.Accounts (
    Id int NOT NULL CONSTRAINT PK_Accounts PRIMARY KEY,
    Balance int NOT NULL CHECK (Balance>=0)
);
INSERT dbo.Accounts VALUES (1,1000),(3,3000);
SELECT name,is_read_committed_snapshot_on,snapshot_isolation_state_desc
FROM sys.databases WHERE database_id=DB_ID();
GO

-- [CONNECT] Выполнить в B после подготовки.
USE [iu9-lab10];
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 30000;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT @@SPID AS SessionB;
GO

-- [RESET] Перед КАЖДЫМ опытом; A и B должны закончить предыдущий опыт.
IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
DELETE dbo.Accounts WHERE Id=2;
UPDATE dbo.Accounts SET Balance=1000 WHERE Id=1;
SELECT * FROM dbo.Accounts ORDER BY Id;
GO

-- [RU] Сначала запустить этот блок B, сразу после него RU в A.
BEGIN TRANSACTION;
UPDATE dbo.Accounts SET Balance=1100 WHERE Id=1;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
ROLLBACK TRANSACTION;
GO

-- [RC] Запустить во время паузы RC в A. Изменение сразу фиксируется.
UPDATE dbo.Accounts SET Balance=1100 WHERE Id=1;
SELECT * FROM dbo.Accounts WHERE Id=1;
GO

-- [RR] Во время паузы A: INSERT проходит, UPDATE ждёт окончания A.
INSERT dbo.Accounts VALUES (2,2000);
BEGIN TRANSACTION;
UPDATE dbo.Accounts SET Balance=1100 WHERE Id=1;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
ROLLBACK TRANSACTION;
GO

-- [SER] Во время паузы A: INSERT ждёт освобождения диапазона, затем проходит.
BEGIN TRANSACTION;
INSERT dbo.Accounts VALUES (2,2000);
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
COMMIT TRANSACTION;
GO

-- [SNAP] Во время паузы A: изменяем строку и добавляем фантом без ожидания читателя.
BEGIN TRANSACTION;
UPDATE dbo.Accounts SET Balance=1100 WHERE Id=1;
INSERT dbo.Accounts VALUES (2,2000);
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
COMMIT TRANSACTION;
GO

-- [FINISH] После всех опытов или при прерывании запроса выполнить в обоих окнах.
IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SET LOCK_TIMEOUT -1;
SELECT @@SPID AS SessionId,@@TRANCOUNT AS OpenTransactions;
GO
