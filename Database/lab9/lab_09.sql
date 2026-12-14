-- Лабораторная №9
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
DROP VIEW IF EXISTS dbo.vStudentsWithCards;
DROP TABLE IF EXISTS dbo.StudentCards;
DROP TABLE IF EXISTS dbo.Students;
GO
CREATE TABLE dbo.Students (
    StudentId int IDENTITY PRIMARY KEY CLUSTERED,
    FullName nvarchar(100) NOT NULL,
    StudyYear tinyint NOT NULL CHECK (StudyYear BETWEEN 1 AND 6),
    Scholarship decimal(10,2) NOT NULL CHECK (Scholarship >= 0)
);
CREATE TABLE dbo.StudentCards (
    -- Общий PK/FK: не более одного билета для каждого студента.
    StudentId int NOT NULL CONSTRAINT PK_StudentCards PRIMARY KEY,
    CardNumber nvarchar(20) NOT NULL CONSTRAINT UQ_StudentCards_CardNumber UNIQUE,
    IssuedOn date NOT NULL,
    CONSTRAINT FK_StudentCards_Students FOREIGN KEY (StudentId)
        REFERENCES dbo.Students(StudentId)
);
INSERT dbo.Students(FullName,StudyYear,Scholarship) VALUES
(N'Иванов Иван',1,0),(N'Петров Пётр',1,0),
(N'Сидорова Анна',2,3000),(N'Смирнов Алексей',1,0);
INSERT dbo.StudentCards(StudentId,CardNumber,IssuedOn) VALUES
(1,N'IU9-001','20260901'),(2,N'IU9-002','20260901'),
(3,N'IU9-003','20260901'),(4,N'IU9-004','20260901');
GO
CREATE VIEW dbo.vStudentsWithCards AS
SELECT s.StudentId,s.FullName,s.StudyYear,s.Scholarship,c.CardNumber,c.IssuedOn
FROM dbo.Students AS s JOIN dbo.StudentCards AS c ON c.StudentId=s.StudentId;
GO
-- 1. AFTER-триггеры Students.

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

-- 2. INSTEAD OF-триггеры представления.
CREATE TRIGGER dbo.tr_vStudentsWithCards_Insert ON dbo.vStudentsWithCards
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    -- Через VIEW вставляем одного студента за команду.
    IF (SELECT COUNT(*) FROM inserted)>1
        THROW 50092,N'Вставляйте через представление по одному студенту.',1;
    IF EXISTS (SELECT 1 FROM inserted WHERE StudentId IS NOT NULL)
        THROW 50091,N'StudentId формируется автоматически.',1;

    INSERT dbo.Students(FullName,StudyYear,Scholarship)
    SELECT FullName,StudyYear,Scholarship FROM inserted;

    DECLARE @StudentId int=CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.StudentCards(StudentId,CardNumber,IssuedOn)
    SELECT @StudentId,CardNumber,IssuedOn FROM inserted;
END;
GO
CREATE TRIGGER dbo.tr_vStudentsWithCards_Update ON dbo.vStudentsWithCards
INSTEAD OF UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    IF UPDATE(StudentId)
        THROW 50091,N'Изменять общий StudentId нельзя.',1;

    UPDATE c SET CardNumber=i.CardNumber,IssuedOn=i.IssuedOn
    FROM dbo.StudentCards AS c JOIN inserted AS i ON i.StudentId=c.StudentId;
    UPDATE s SET FullName=i.FullName,StudyYear=i.StudyYear,Scholarship=i.Scholarship
    FROM dbo.Students AS s JOIN inserted AS i ON i.StudentId=s.StudentId;
END;
GO
CREATE TRIGGER dbo.tr_vStudentsWithCards_Delete ON dbo.vStudentsWithCards
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DELETE c FROM dbo.StudentCards AS c JOIN deleted AS d ON d.StudentId=c.StudentId;
    DELETE s FROM dbo.Students AS s JOIN deleted AS d ON d.StudentId=s.StudentId;
END;
GO

-- INSERT: создаются студент и его билет.
INSERT dbo.vStudentsWithCards(FullName,StudyYear,Scholarship,CardNumber,IssuedOn)
VALUES (N'Орлов Иван',1,0,N'TEST-901','20260901');
DECLARE @TestId int=(SELECT StudentId FROM dbo.StudentCards WHERE CardNumber=N'TEST-901');
SELECT N'INSERT' AS Test,* FROM dbo.vStudentsWithCards WHERE StudentId=@TestId;

-- UPDATE: одна команда меняет обе таблицы.
UPDATE dbo.vStudentsWithCards
SET FullName=N'Орлов Иван Иванович',Scholarship=100,
    CardNumber=N'TEST-901-U',IssuedOn='20260902'
WHERE StudentId=@TestId;
SELECT N'UPDATE' AS Test,* FROM dbo.vStudentsWithCards WHERE StudentId=@TestId;

-- DELETE: билет удаляется первым, затем студент.
DELETE FROM dbo.vStudentsWithCards WHERE StudentId=@TestId;
SELECT N'DELETE' AS Test,
 (SELECT COUNT(*) FROM dbo.Students WHERE StudentId=@TestId) AS StudentsRemaining,
 (SELECT COUNT(*) FROM dbo.StudentCards WHERE StudentId=@TestId) AS CardsRemaining;
GO

-- Ошибка AFTER UPDATE откатывает и стипендию, и уже изменённый билет.
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.vStudentsWithCards
    SET Scholarship=2500,IssuedOn='20260902'
    WHERE StudentId=3;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>50090 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError,ERROR_MESSAGE() AS Message;
END CATCH;
GO

SELECT * FROM dbo.vStudentsWithCards ORDER BY StudentId;
SELECT @@TRANCOUNT AS OpenTransactions;
GO
