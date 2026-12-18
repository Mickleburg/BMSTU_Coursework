-- Лабораторная №14
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Вертикальные фрагменты: разные столбцы одного студента, общий ключ.
USE [iu9-lab13-1];
GO
DROP VIEW IF EXISTS dbo.vStudentsVertical;
DROP TABLE IF EXISTS dbo.StudentsMain;
GO
CREATE TABLE dbo.StudentsMain (
    StudentId int PRIMARY KEY,
    FullName nvarchar(100) NOT NULL
);
GO
USE [iu9-lab13-2];
GO
DROP TABLE IF EXISTS dbo.StudentsStudy;
GO
CREATE TABLE dbo.StudentsStudy (
    StudentId int PRIMARY KEY,
    StudyYear tinyint NOT NULL CHECK (StudyYear BETWEEN 1 AND 6),
    Scholarship decimal(10,2) NOT NULL CHECK (Scholarship >= 0)
);
GO

-- 2. Представление собирает полную запись по общему StudentId.
USE [iu9-lab13-1];
GO
CREATE OR ALTER VIEW dbo.vStudentsVertical AS
SELECT m.StudentId, m.FullName, s.StudyYear, s.Scholarship
FROM dbo.StudentsMain AS m
JOIN [iu9-lab13-2].dbo.StudentsStudy AS s ON s.StudentId = m.StudentId;
GO
CREATE OR ALTER TRIGGER dbo.tr_vStudentsVertical_Insert ON dbo.vStudentsVertical
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.StudentsMain(StudentId, FullName)
    SELECT StudentId, FullName FROM inserted;
    INSERT [iu9-lab13-2].dbo.StudentsStudy(StudentId, StudyYear, Scholarship)
    SELECT StudentId, StudyYear, Scholarship FROM inserted;
END;
GO
CREATE OR ALTER TRIGGER dbo.tr_vStudentsVertical_Update ON dbo.vStudentsVertical
INSTEAD OF UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF UPDATE(StudentId)
        THROW 50140, N'Изменять общий StudentId нельзя.', 1;

    UPDATE m SET FullName = i.FullName
    FROM dbo.StudentsMain AS m JOIN inserted AS i ON i.StudentId = m.StudentId;
    UPDATE s SET StudyYear = i.StudyYear, Scholarship = i.Scholarship
    FROM [iu9-lab13-2].dbo.StudentsStudy AS s
    JOIN inserted AS i ON i.StudentId = s.StudentId;
END;
GO
CREATE OR ALTER TRIGGER dbo.tr_vStudentsVertical_Delete ON dbo.vStudentsVertical
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM [iu9-lab13-2].dbo.StudentsStudy
    WHERE StudentId IN (SELECT StudentId FROM deleted);
    DELETE FROM dbo.StudentsMain
    WHERE StudentId IN (SELECT StudentId FROM deleted);
END;
GO

-- Все изменения выполняются через представление и затрагивают оба фрагмента.
INSERT dbo.vStudentsVertical(StudentId, FullName, StudyYear, Scholarship) VALUES
(1, N'Иванов Иван', 1, 0), (2, N'Петров Пётр', 1, 1000),
(3, N'Сидорова Анна', 2, 3000);
SELECT * FROM dbo.vStudentsVertical ORDER BY StudentId;

UPDATE dbo.vStudentsVertical
SET FullName = N'Петров Пётр Сергеевич', StudyYear = 2, Scholarship = 2000
WHERE StudentId = 2;
SELECT * FROM dbo.vStudentsVertical WHERE StudentId = 2;

DELETE FROM dbo.vStudentsVertical WHERE StudentId = 3;
SELECT * FROM dbo.vStudentsVertical ORDER BY StudentId;
SELECT * FROM dbo.StudentsMain ORDER BY StudentId;
SELECT * FROM [iu9-lab13-2].dbo.StudentsStudy ORDER BY StudentId;
GO
