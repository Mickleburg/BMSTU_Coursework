-- Лабораторная №10, сессия A: чтение
-- [CONNECT] Один раз в этом окне
USE [iu9-lab10];
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 30000;
SELECT @@SPID AS SessionA;
GO

-- [RU] Уровень READ UNCOMMITTED. В течение паузы выполнить соответствующий блок B.
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
BEGIN TRANSACTION;
SELECT Id,Balance FROM dbo.Accounts WHERE Id=1;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
SELECT Id,Balance FROM dbo.Accounts WHERE Id=1;
COMMIT TRANSACTION;
GO

-- [RC] Уровень READ COMMITTED. В течение паузы выполнить соответствующий блок B.
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
BEGIN TRANSACTION;
SELECT Id,Balance FROM dbo.Accounts WHERE Id=1;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
SELECT Id,Balance FROM dbo.Accounts WHERE Id=1;
COMMIT TRANSACTION;
GO

-- [RR] Уровень REPEATABLE READ. В течение паузы выполнить соответствующий блок B.
SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
BEGIN TRANSACTION;
SELECT Id,Balance FROM dbo.Accounts WITH (ROWLOCK) WHERE Id>=1 AND Id<3;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
SELECT Id,Balance FROM dbo.Accounts WITH (ROWLOCK) WHERE Id>=1 AND Id<3;
COMMIT TRANSACTION;
GO

-- [SER] Уровень SERIALIZABLE. В течение паузы выполнить соответствующий блок B.
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
BEGIN TRANSACTION;
SELECT Id,Balance FROM dbo.Accounts WITH (ROWLOCK) WHERE Id>=1 AND Id<3;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
SELECT Id,Balance FROM dbo.Accounts WITH (ROWLOCK) WHERE Id>=1 AND Id<3;
COMMIT TRANSACTION;
GO

-- [SNAP] Уровень SNAPSHOT. В течение паузы выполнить соответствующий блок B.
SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
BEGIN TRANSACTION;
SELECT Id,Balance FROM dbo.Accounts ORDER BY Id;
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
WAITFOR DELAY '00:00:15';
SELECT request_session_id AS SessionId,resource_type,request_mode,request_status
FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID()
ORDER BY request_session_id,resource_type;
SELECT Id,Balance FROM dbo.Accounts ORDER BY Id;
-- B уже изменил Id=1: попытка обновления из старого снимка даёт 3960.
BEGIN TRY
    UPDATE dbo.Accounts SET Balance=Balance+10 WHERE Id=1;
    THROW 51001,N'Конфликт не возник: проверьте, запускался ли блок SNAP в B.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>3960 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError,ERROR_MESSAGE() AS Message;
END CATCH;
GO

-- [FINISH] После опытов или при прерывании запроса выполнить в обоих окнах.
IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SET LOCK_TIMEOUT -1;
SELECT @@SPID AS SessionId,@@TRANCOUNT AS OpenTransactions;
GO
