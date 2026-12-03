-- Лабораторная №9. Самостоятельный запуск всего файла в SSMS: F5.
-- Другие лабораторные выполнять не требуется. Повторный запуск пересоздаёт объекты этой БД.
USE master;
GO
IF DB_ID(N'iu9-lab9') IS NULL EXEC(N'CREATE DATABASE [iu9-lab9]');
GO
USE [iu9-lab9];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
DROP VIEW IF EXISTS dbo.vStudentsWithGroups;
DROP TABLE IF EXISTS dbo.Students;
DROP TABLE IF EXISTS dbo.Groups;
GO
CREATE TABLE dbo.Groups (
    GroupId int PRIMARY KEY,
    GroupName nvarchar(20) NOT NULL UNIQUE
);
INSERT dbo.Groups VALUES (0,N'Без группы'),(10,N'ИУ9-31Б'),(20,N'ИУ9-32Б');
CREATE TABLE dbo.Students (
    StudentId int IDENTITY PRIMARY KEY CLUSTERED,
    FullName nvarchar(100) NOT NULL,
    StudyYear tinyint NOT NULL CHECK (StudyYear BETWEEN 1 AND 6),
    Scholarship decimal(10,2) NOT NULL CHECK (Scholarship >= 0),
    GroupId int REFERENCES dbo.Groups(GroupId)
);
INSERT dbo.Students(FullName,StudyYear,Scholarship,GroupId) VALUES
(N'Иванов Иван',1,0,10),(N'Петров Пётр',1,0,10),
(N'Сидорова Анна',2,3000,20),(N'Смирнов Алексей',1,0,0);
GO
-- Самостоятельная подготовка JOIN-представления из задания №7.
CREATE VIEW dbo.vStudentsWithGroups AS
SELECT s.StudentId,s.FullName,s.StudyYear,s.Scholarship,g.GroupId,g.GroupName
FROM dbo.Students s JOIN dbo.Groups g ON g.GroupId=s.GroupId;
GO
-- 1. Триггеры таблицы: AFTER INSERT, UPDATE, DELETE.

CREATE TRIGGER dbo.tr_Students_Insert ON dbo.Students
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    DECLARE @Rows int = (SELECT COUNT(*) FROM inserted);
    PRINT CONCAT(N'AFTER INSERT Students: строк = ', @Rows);
END;
GO

CREATE TRIGGER dbo.tr_Students_Update ON dbo.Students
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    -- Сравниваем все пары старых/новых строк, а не одну произвольную строку.
    IF EXISTS (
        SELECT 1 FROM inserted AS i
        JOIN deleted AS d ON d.StudentId = i.StudentId
        WHERE i.Scholarship < d.Scholarship
    )
        THROW 50090, N'Уменьшение стипендии запрещено учебным правилом.', 1;

    DECLARE @Rows int = (SELECT COUNT(*) FROM inserted);
    PRINT CONCAT(N'AFTER UPDATE Students: строк = ', @Rows);
END;
GO

CREATE TRIGGER dbo.tr_Students_Delete ON dbo.Students
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Rows int = (SELECT COUNT(*) FROM deleted);
    PRINT CONCAT(N'AFTER DELETE Students: строк = ', @Rows);
END;
GO

-- 2. INSTEAD OF триггеры существующего представления из пункта 2 работы №7.
-- INSERT добавляет студентов в существующие группы.
-- UPDATE изменяет поля студентов и, при указании GroupName, название группы.
-- DELETE удаляет студентов; общие для нескольких студентов группы сохраняются.

CREATE TRIGGER dbo.tr_vStudentsWithGroups_Insert ON dbo.vStudentsWithGroups
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    IF EXISTS (SELECT 1 FROM inserted WHERE StudentId IS NOT NULL)
        THROW 50091, N'StudentId при вставке не задаётся: его формирует IDENTITY.', 1;

    IF EXISTS (
        SELECT 1 FROM inserted AS i
        LEFT JOIN dbo.Groups AS g ON g.GroupId = i.GroupId
        WHERE g.GroupId IS NULL
           OR (i.GroupName IS NOT NULL AND i.GroupName <> g.GroupName)
    )
        THROW 50092, N'Укажите существующую группу и согласованное название.', 1;

    INSERT INTO dbo.Students (FullName, StudyYear, Scholarship, GroupId)
    SELECT FullName, StudyYear, Scholarship, GroupId FROM inserted;
    DECLARE @Rows int = (SELECT COUNT(*) FROM inserted);
    PRINT CONCAT(N'INSTEAD OF INSERT представления: строк = ', @Rows);
END;
GO

CREATE TRIGGER dbo.tr_vStudentsWithGroups_Update ON dbo.vStudentsWithGroups
INSTEAD OF UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    IF UPDATE(StudentId) OR UPDATE(GroupId)
        THROW 50091, N'Изменение идентификаторов через представление запрещено.', 1;

    IF UPDATE(GroupName)
    BEGIN
        -- Несколько студентов одной группы должны задавать одно её название.
        IF EXISTS (SELECT 1 FROM inserted WHERE GroupName IS NULL)
           OR EXISTS (SELECT GroupId FROM inserted
                      GROUP BY GroupId HAVING COUNT(DISTINCT GroupName) > 1)
            THROW 50093, N'Для одной группы нужно одно название, отличное от NULL.', 1;

        UPDATE g SET GroupName = i.GroupName
        FROM dbo.Groups AS g
        JOIN (SELECT GroupId, MAX(GroupName) AS GroupName
              FROM inserted GROUP BY GroupId) AS i ON i.GroupId = g.GroupId;
    END;

    UPDATE s SET FullName = i.FullName, StudyYear = i.StudyYear,
                 Scholarship = i.Scholarship
    FROM dbo.Students AS s JOIN inserted AS i ON i.StudentId = s.StudentId;
    DECLARE @Rows int = (SELECT COUNT(*) FROM inserted);
    PRINT CONCAT(N'INSTEAD OF UPDATE представления: строк = ', @Rows);
END;
GO

CREATE TRIGGER dbo.tr_vStudentsWithGroups_Delete ON dbo.vStudentsWithGroups
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DELETE s FROM dbo.Students AS s JOIN deleted AS d ON d.StudentId = s.StudentId;
    DECLARE @Rows int = (SELECT COUNT(*) FROM deleted);
    PRINT CONCAT(N'INSTEAD OF DELETE представления: строк = ', @Rows);
END;
GO

-- Проверка INSERT/UPDATE/DELETE представления для двух строк сразу.
BEGIN TRANSACTION;
INSERT INTO dbo.vStudentsWithGroups (FullName, StudyYear, Scholarship, GroupId)
VALUES (N'Лаб9: Орлов', 1, 0, 10), (N'Лаб9: Волкова', 2, 1000, 20);
SELECT N'2. INSERT представления' AS Test, *
FROM dbo.vStudentsWithGroups WHERE FullName LIKE N'Лаб9:%' ORDER BY StudentId;

-- Одной командой меняются поля двух базовых таблиц.
UPDATE dbo.vStudentsWithGroups
SET FullName = CONCAT(FullName, N' *'), Scholarship = Scholarship + 100,
    GroupName = CONCAT(GroupName, N' *')
WHERE FullName LIKE N'Лаб9:%';
SELECT N'2. UPDATE представления: обе таблицы' AS Test, *
FROM dbo.vStudentsWithGroups WHERE FullName LIKE N'Лаб9:%' ORDER BY StudentId;

DELETE FROM dbo.vStudentsWithGroups WHERE FullName LIKE N'Лаб9:%';
SELECT N'2. DELETE представления' AS Test, COUNT(*) AS RemainingRows
FROM dbo.vStudentsWithGroups WHERE FullName LIKE N'Лаб9:%';
SELECT N'2. Родительские группы остались' AS Test, GroupId, GroupName
FROM dbo.Groups WHERE GroupId IN (10, 20) ORDER BY GroupId;
ROLLBACK TRANSACTION;
GO

-- Снижение через представление также запрещает AFTER UPDATE базовой таблицы.
-- Откатывается и предшествующее переименование группы внутри INSTEAD OF.
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.vStudentsWithGroups
    SET Scholarship = Scholarship - 500, GroupName = N'Не сохранять'
    WHERE StudentId = 3;
    THROW 50999, N'Ожидаемая ошибка триггера не возникла.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 50090 THROW;
    SELECT N'2. Ошибка таблицы откатывает обе таблицы' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
SELECT N'2. Студент и название группы восстановлены' AS Test, *
FROM dbo.vStudentsWithGroups WHERE StudentId = 3;
GO

SELECT N'Итог' AS Test, * FROM dbo.vStudentsWithGroups ORDER BY StudentId;
SELECT name,is_instead_of_trigger,is_disabled FROM sys.triggers;
SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS OpenTransactions;
GO
