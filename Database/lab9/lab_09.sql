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

CREATE OR ALTER TRIGGER dbo.tr_Students_Insert ON dbo.Students
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    DECLARE @Rows int = (SELECT COUNT(*) FROM inserted);
    PRINT CONCAT(N'AFTER INSERT Students: строк = ', @Rows);
END;
GO

CREATE OR ALTER TRIGGER dbo.tr_Students_Update ON dbo.Students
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

CREATE OR ALTER TRIGGER dbo.tr_Students_Delete ON dbo.Students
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
CREATE OR ALTER TRIGGER dbo.tr_vStudentsWithCards_Insert
ON dbo.vStudentsWithCards
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    DECLARE @NewStudents TABLE (
        StudentId int PRIMARY KEY,
        CardNumber nvarchar(20),
        IssuedOn date
    );

    -- Вставляем всех студентов и сохраняем их новые ID.
    MERGE dbo.Students AS target
    USING inserted AS source ON 1 = 0
    WHEN NOT MATCHED THEN
        INSERT (FullName, StudyYear, Scholarship)
        VALUES (source.FullName, source.StudyYear,
                source.Scholarship)
    OUTPUT inserted.StudentId,
           source.CardNumber,
           source.IssuedOn
    INTO @NewStudents (StudentId, CardNumber, IssuedOn);

    -- Создаём соответствующие билеты.
    INSERT INTO dbo.StudentCards
        (StudentId, CardNumber, IssuedOn)
    SELECT StudentId, CardNumber, IssuedOn
    FROM @NewStudents;
END;
GO

CREATE OR ALTER TRIGGER dbo.tr_vStudentsWithCards_Update ON dbo.vStudentsWithCards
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
CREATE OR ALTER TRIGGER dbo.tr_vStudentsWithCards_Delete ON dbo.vStudentsWithCards
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DELETE c FROM dbo.StudentCards AS c JOIN deleted AS d ON d.StudentId=c.StudentId;
    DELETE s FROM dbo.Students AS s JOIN deleted AS d ON d.StudentId=s.StudentId;
END;
GO

-- INSERT нескольких строк: одинаковые ФИО, разные билеты и стипендии.
INSERT dbo.vStudentsWithCards(FullName,StudyYear,Scholarship,CardNumber,IssuedOn)
VALUES (N'Орлов Иван',1,0,N'TEST-901','20260901'),
       (N'Орлов Иван',2,1000,N'TEST-902','20260902');
SELECT N'INSERT' AS Test,* FROM dbo.vStudentsWithCards
WHERE CardNumber LIKE N'TEST-90%' ORDER BY StudentId;

-- UPDATE меняет данные и студента, и билета для обеих строк.
UPDATE dbo.vStudentsWithCards
SET FullName=N'Орлов Иван Иванович',Scholarship=Scholarship+100,
    CardNumber=CardNumber+N'-U',IssuedOn='20260903'
WHERE CardNumber LIKE N'TEST-90%';
SELECT N'UPDATE' AS Test,* FROM dbo.vStudentsWithCards
WHERE CardNumber LIKE N'TEST-90%' ORDER BY StudentId;

-- DELETE удаляет сначала билеты, затем студентов.
DELETE FROM dbo.vStudentsWithCards WHERE CardNumber LIKE N'TEST-90%';
SELECT N'DELETE' AS Test,
 (SELECT COUNT(*) FROM dbo.Students WHERE FullName=N'Орлов Иван Иванович') AS StudentsRemaining,
 (SELECT COUNT(*) FROM dbo.StudentCards WHERE CardNumber LIKE N'TEST-90%') AS CardsRemaining;
GO

-- Ошибка AFTER UPDATE откатывает и стипендию, и уже изменённый билет.
BEGIN TRY
    UPDATE dbo.vStudentsWithCards
    SET Scholarship=2500,IssuedOn='20260902'
    WHERE StudentId=3;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>50090 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError,ERROR_MESSAGE() AS Message;
END CATCH;
SELECT N'После отката' AS Test,* FROM dbo.vStudentsWithCards WHERE StudentId=3;
GO

-- UPDATE(StudentId) запрещает даже присваивание ключа самому себе.
BEGIN TRY
    UPDATE dbo.vStudentsWithCards SET StudentId=StudentId WHERE StudentId=3;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>50091 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError,ERROR_MESSAGE() AS Message;
END CATCH;
GO

-- Ноль строк: с проверками триггеры сразу выходят; без них AFTER печатают 0.
PRINT N'Пустые INSERT, UPDATE, DELETE таблицы Students';
INSERT dbo.Students(FullName,StudyYear,Scholarship)
SELECT N'Тест',1,0 WHERE 1=0;
UPDATE dbo.Students SET Scholarship=Scholarship-1 WHERE 1=0;
DELETE FROM dbo.Students WHERE 1=0;

PRINT N'Пустые INSERT, UPDATE, DELETE представления';
INSERT dbo.vStudentsWithCards(FullName,StudyYear,Scholarship,CardNumber,IssuedOn)
SELECT N'Тест',1,0,N'EMPTY-TEST',CONVERT(date,'20260901') WHERE 1=0;
UPDATE dbo.vStudentsWithCards SET Scholarship=Scholarship-1 WHERE 1=0;
DELETE FROM dbo.vStudentsWithCards WHERE 1=0;
GO

-- Без раннего RETURN UPDATE(StudentId) даёт 50091 даже при нуле строк:
-- он проверяет наличие столбца в SET, а не количество изменённых строк.
BEGIN TRY
    UPDATE dbo.vStudentsWithCards SET StudentId=StudentId WHERE 1=0;
    PRINT N'UPDATE StudentId: 0 строк, ошибки нет.';
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>50091 THROW;
    SELECT ERROR_NUMBER() AS ExpectedError,ERROR_MESSAGE() AS Message;
END CATCH;
GO

SELECT * FROM dbo.vStudentsWithCards ORDER BY StudentId;
SELECT @@TRANCOUNT AS OpenTransactions;
GO
