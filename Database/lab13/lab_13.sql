-- Лабораторная №13. Запуск всего файла в SSMS: F5.
-- При повторном запуске пересоздаются только учебные объекты этой работы.
USE master;
GO
IF DB_ID(N'iu9-lab13-1') IS NULL EXEC(N'CREATE DATABASE [iu9-lab13-1]');
IF DB_ID(N'iu9-lab13-2') IS NULL EXEC(N'CREATE DATABASE [iu9-lab13-2]');
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1–2. Две базы и горизонтальные фрагменты с одинаковыми столбцами.
USE [iu9-lab13-1];
GO
DROP VIEW IF EXISTS dbo.vStudents;
DROP TABLE IF EXISTS dbo.Students1;
GO
CREATE TABLE dbo.Students1 (
    StudentId int PRIMARY KEY CHECK (StudentId < 1000),
    FullName nvarchar(100) NOT NULL,
    Scholarship decimal(10,2) NOT NULL
);
GO
USE [iu9-lab13-2];
GO
DROP VIEW IF EXISTS dbo.vStudents;
DROP TABLE IF EXISTS dbo.Students2;
GO
CREATE TABLE dbo.Students2 (
    StudentId int PRIMARY KEY CHECK (StudentId >= 1000),
    FullName nvarchar(100) NOT NULL,
    Scholarship decimal(10,2) NOT NULL
);
GO

-- 3. Одинаковое секционированное представление в каждой базе.
CREATE OR ALTER VIEW dbo.vStudents AS
SELECT StudentId, FullName, Scholarship FROM [iu9-lab13-1].dbo.Students1
UNION ALL
SELECT StudentId, FullName, Scholarship FROM [iu9-lab13-2].dbo.Students2;
GO
USE [iu9-lab13-1];
GO
CREATE OR ALTER VIEW dbo.vStudents AS
SELECT StudentId, FullName, Scholarship FROM [iu9-lab13-1].dbo.Students1
UNION ALL
SELECT StudentId, FullName, Scholarship FROM [iu9-lab13-2].dbo.Students2;
GO

-- SQL Server направляет каждую строку в подходящий по CHECK фрагмент.
INSERT dbo.vStudents(StudentId, FullName, Scholarship) VALUES
(1, N'Иванов Иван', 0), (2, N'Петров Пётр', 1000),
(1000, N'Сидорова Анна', 3000), (1001, N'Смирнов Алексей', 1500);
SELECT * FROM dbo.vStudents ORDER BY StudentId;

UPDATE [iu9-lab13-2].dbo.vStudents
SET Scholarship = 2000 WHERE StudentId = 1001;
DELETE FROM dbo.vStudents WHERE StudentId = 1000;

SELECT * FROM dbo.vStudents ORDER BY StudentId;
SELECT * FROM [iu9-lab13-1].dbo.Students1 ORDER BY StudentId;
SELECT * FROM [iu9-lab13-2].dbo.Students2 ORDER BY StudentId;
GO
