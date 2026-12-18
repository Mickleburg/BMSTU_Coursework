-- Лабораторная №15
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [iu9-lab13-2];
GO
DROP VIEW IF EXISTS dbo.vStudentsWithGroups;
DROP VIEW IF EXISTS dbo.vGroups;
GO

-- 1. Группы и студенты находятся в разных базах. Связь 1:N по GroupId.
USE [iu9-lab13-1];
GO
DROP VIEW IF EXISTS dbo.vStudentsWithGroups;
DROP VIEW IF EXISTS dbo.vGroups;
DROP TABLE IF EXISTS dbo.Groups;
GO
CREATE TABLE dbo.Groups (
    GroupId int IDENTITY PRIMARY KEY,
    GroupName nvarchar(20) NOT NULL UNIQUE
);
GO
USE [iu9-lab13-2];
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
        LEFT JOIN [iu9-lab13-1].dbo.Groups AS g ON g.GroupId = i.GroupId
        WHERE g.GroupId IS NULL
    )
        THROW 50150, N'Указанная группа не существует.', 1;
END;
GO
USE [iu9-lab13-1];
GO
CREATE OR ALTER TRIGGER dbo.tr_Groups_Delete ON dbo.Groups
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM deleted AS d
        JOIN [iu9-lab13-2].dbo.Students AS s ON s.GroupId = d.GroupId
    )
        THROW 50151, N'Нельзя удалить группу, пока в ней есть студенты.', 1;
END;
GO

-- В обеих базах GroupName меняем через vGroups, студента переводим по GroupId.
CREATE OR ALTER VIEW dbo.vGroups AS
SELECT GroupId, GroupName FROM [iu9-lab13-1].dbo.Groups;
GO

CREATE OR ALTER VIEW dbo.vStudentsWithGroups AS
SELECT s.StudentId, s.FullName, s.GroupId,
       (SELECT g.GroupName FROM [iu9-lab13-1].dbo.Groups AS g
        WHERE g.GroupId = s.GroupId) AS GroupName
FROM [iu9-lab13-2].dbo.Students AS s;
GO

USE [iu9-lab13-2];
GO
CREATE OR ALTER VIEW dbo.vGroups AS
SELECT GroupId, GroupName FROM [iu9-lab13-1].dbo.Groups;
GO

CREATE OR ALTER VIEW dbo.vStudentsWithGroups AS
SELECT s.StudentId, s.FullName, s.GroupId,
       (SELECT g.GroupName FROM [iu9-lab13-1].dbo.Groups AS g
        WHERE g.GroupId = s.GroupId) AS GroupName
FROM [iu9-lab13-2].dbo.Students AS s;
GO

-- В первой базе добавляем группы и студентов через представления.
USE [iu9-lab13-1];
GO
INSERT dbo.vGroups(GroupName) VALUES (N'ИУ9-31Б'), (N'ИУ9-32Б');
INSERT dbo.vStudentsWithGroups(StudentId, FullName, GroupId) VALUES
(1, N'Иванов Иван', 1), (2, N'Петров Пётр', 1), (3, N'Сидорова Анна', 2);
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO

-- Во второй базе переводим студента и переименовываем группу.
USE [iu9-lab13-2];
GO
UPDATE dbo.vStudentsWithGroups SET GroupId = 2 WHERE StudentId = 2;
UPDATE dbo.vGroups SET GroupName = N'ИУ9-33Б' WHERE GroupId = 2;
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO

-- Ожидаемый запрет: группу со студентами удалить нельзя.
BEGIN TRY
    DELETE FROM dbo.vGroups WHERE GroupId = 2;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 50151 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError, ERROR_MESSAGE() AS Message;
END CATCH;
GO

-- Удаляем студента и затем освободившуюся группу.
DELETE FROM dbo.vStudentsWithGroups WHERE StudentId = 1;
DELETE FROM dbo.vGroups WHERE GroupId = 1;
SELECT * FROM dbo.vGroups ORDER BY GroupId;
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO

-- В первой базе видны те же изменения.
USE [iu9-lab13-1];
GO
SELECT * FROM dbo.vGroups ORDER BY GroupId;
SELECT * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO
