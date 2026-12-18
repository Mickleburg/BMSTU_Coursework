-- Лабораторная №15. Запуск всего файла в SSMS: F5.
-- Лабораторные №13–14 не требуются; используются собственные две базы.
USE master;
GO
IF DB_ID(N'iu9-lab15-1') IS NULL EXEC(N'CREATE DATABASE [iu9-lab15-1]');
IF DB_ID(N'iu9-lab15-2') IS NULL EXEC(N'CREATE DATABASE [iu9-lab15-2]');
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Группы и студенты находятся в разных базах. Связь 1:N по GroupId.
USE [iu9-lab15-1];
GO
DROP VIEW IF EXISTS dbo.vStudentsWithGroups;
DROP TABLE IF EXISTS dbo.Groups;
GO
CREATE TABLE dbo.Groups (
    GroupId int IDENTITY PRIMARY KEY,
    GroupName nvarchar(20) NOT NULL UNIQUE
);
GO
USE [iu9-lab15-2];
GO
DROP TABLE IF EXISTS dbo.Students;
GO
CREATE TABLE dbo.Students (
    StudentId int PRIMARY KEY,
    FullName nvarchar(100) NOT NULL,
    GroupId int NOT NULL
);
GO

-- 2. FOREIGN KEY между базами не поддерживается: связь проверяет триггер.
CREATE OR ALTER TRIGGER dbo.tr_Students_CheckGroup ON dbo.Students
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM inserted AS i
        LEFT JOIN [iu9-lab15-1].dbo.Groups AS g ON g.GroupId = i.GroupId
        WHERE g.GroupId IS NULL
    )
        THROW 50150, N'Указанная группа не существует.', 1;
END;
GO
USE [iu9-lab15-1];
GO
CREATE OR ALTER TRIGGER dbo.tr_Groups_Delete ON dbo.Groups
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM deleted AS d
        JOIN [iu9-lab15-2].dbo.Students AS s ON s.GroupId = d.GroupId
    )
        THROW 50151, N'Нельзя удалить группу, пока в ней есть студенты.', 1;
END;
GO
CREATE OR ALTER VIEW dbo.vStudentsWithGroups AS
SELECT s.StudentId, s.FullName, g.GroupId, g.GroupName
FROM [iu9-lab15-2].dbo.Students AS s
JOIN dbo.Groups AS g ON g.GroupId = s.GroupId;
GO

INSERT dbo.Groups(GroupName) VALUES (N'ИУ9-31Б'), (N'ИУ9-32Б');
INSERT [iu9-lab15-2].dbo.Students(StudentId, FullName, GroupId) VALUES
(1, N'Иванов Иван', 1), (2, N'Петров Пётр', 1), (3, N'Сидорова Анна', 2);
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;

-- Перевод студента и изменение названия группы.
UPDATE [iu9-lab15-2].dbo.Students SET GroupId = 2 WHERE StudentId = 2;
UPDATE dbo.Groups SET GroupName = N'ИУ9-33Б' WHERE GroupId = 2;
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO

-- Ожидаемый запрет: группу со студентами удалить нельзя.
BEGIN TRY
    DELETE FROM dbo.Groups WHERE GroupId = 2;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 50151 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError, ERROR_MESSAGE() AS Message;
END CATCH;
GO

-- После удаления последнего студента из группы её можно удалить.
DELETE FROM [iu9-lab15-2].dbo.Students WHERE StudentId = 1;
DELETE FROM dbo.Groups WHERE GroupId = 1;
SELECT * FROM dbo.Groups ORDER BY GroupId;
SELECT * FROM [iu9-lab15-2].dbo.Students ORDER BY StudentId;
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO
