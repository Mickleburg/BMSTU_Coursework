-- Лабораторная №7. Самостоятельный запуск всего файла в SSMS: F5.
-- Другие лабораторные выполнять не требуется. Повторный запуск пересоздаёт объекты этой БД.
USE master;
GO
IF DB_ID(N'iu9-lab7') IS NULL EXEC(N'CREATE DATABASE [iu9-lab7]');
GO
USE [iu9-lab7];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO
DROP VIEW IF EXISTS dbo.vSeniorStudents;
DROP VIEW IF EXISTS dbo.vStudentsWithGroups;
DROP VIEW IF EXISTS dbo.vIndexedStudents;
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
    GroupId int REFERENCES dbo.Groups(GroupId),
    CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME()
);
INSERT dbo.Students(FullName,StudyYear,Scholarship,GroupId) VALUES
(N'Иванов Иван',1,0,10),(N'Петров Пётр',1,0,10),
(N'Сидорова Анна',2,3000,20),(N'Смирнов Алексей',1,0,0);
GO
-- 1. Представление на основе одной таблицы из подготовленных исходных таблиц.

CREATE VIEW dbo.vSeniorStudents
AS
    SELECT StudentId, FullName, StudyYear, Scholarship, GroupId
    FROM dbo.Students
    WHERE StudyYear >= 2
    WITH CHECK OPTION;
GO

SELECT N'1. Студенты со второго курса' AS Test, StudentId, FullName,
       StudyYear, Scholarship, GroupId
FROM dbo.vSeniorStudents ORDER BY StudentId;

-- CHECK OPTION запрещает изменение, после которого строка не проходит WHERE.
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.vSeniorStudents SET StudyYear = 1;
    THROW 50011, N'Проверка не состоялась: нужны студенты со второго курса.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 550 THROW;
    SELECT N'1. CHECK OPTION: ожидаемый отказ' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

GO

-- 2. Представление на основе полей обеих связанных таблиц из подготовленных исходных таблиц.

CREATE VIEW dbo.vStudentsWithGroups
AS
    SELECT s.StudentId, s.FullName, s.StudyYear, s.Scholarship,
           g.GroupId, g.GroupName
    FROM dbo.Students AS s
    INNER JOIN dbo.Groups AS g ON g.GroupId = s.GroupId;
GO

SELECT N'2. Студенты и названия групп' AS Test, StudentId, FullName,
       StudyYear, Scholarship, GroupId, GroupName
FROM dbo.vStudentsWithGroups ORDER BY StudentId;
GO

-- 3. Некластеризованный индекс с дополнительными неключевыми полями.

CREATE NONCLUSTERED INDEX IX_Students_StudyYear
    ON dbo.Students (StudyYear)
    INCLUDE (FullName, Scholarship);
GO

-- Индекс покрывает этот запрос: фильтр по ключу, вывод из INCLUDE
SELECT N'3. Покрывающий индекс' AS Test, StudyYear, FullName, Scholarship
FROM dbo.Students WHERE StudyYear = 2;

-- Можно добавить StudentId: это ключ кластеризованного PK таблицы,
-- который уже присутствует в некластеризованном индексе как указатель строки.
SELECT N'3. Добавлен StudentId: покрытие сохраняется' AS Test,
       StudentId, StudyYear, FullName, Scholarship
FROM dbo.Students WHERE StudyYear = 2;
GO

-- 4. Индексированное представление.
-- SCHEMABINDING защищает зависимости; материализация начинается с индекса.

CREATE VIEW dbo.vIndexedStudents
WITH SCHEMABINDING
AS
    SELECT StudentId, FullName, StudyYear, Scholarship
    FROM dbo.Students;
GO

-- Первый индекс на представлении обязательно UNIQUE CLUSTERED.
CREATE UNIQUE CLUSTERED INDEX CIX_vIndexedStudents_StudentId
    ON dbo.vIndexedStudents (StudentId);
GO

-- После него допустим дополнительный некластеризованный индекс.
CREATE NONCLUSTERED INDEX IX_vIndexedStudents_Scholarship
    ON dbo.vIndexedStudents (Scholarship)
    INCLUDE (FullName, StudyYear);
GO

-- NOEXPAND обращается к материализованному представлению, не раскрывая его.
SELECT N'4. Индексированное представление' AS Test,
       StudentId, FullName, StudyYear, Scholarship
FROM dbo.vIndexedStudents WITH (NOEXPAND) ORDER BY StudentId;

SELECT N'4. Поиск по стипендии' AS Test,
       StudentId, FullName, StudyYear, Scholarship
FROM dbo.vIndexedStudents WITH (NOEXPAND)
WHERE Scholarship >= 3000 ORDER BY StudentId;

SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS OpenTransactions;
GO
