-- Лабораторная №8
USE master;
GO
IF DB_ID(N'iu9-lab8') IS NULL EXEC(N'CREATE DATABASE [iu9-lab8]');
GO
USE [iu9-lab8];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Очистка только объектов этой работы для повторного запуска.
DROP PROCEDURE IF EXISTS dbo.uspPrintScholarshipStudents;
DROP PROCEDURE IF EXISTS dbo.uspGetStudentsCursor;
DROP FUNCTION IF EXISTS dbo.fnStudents;
DROP FUNCTION IF EXISTS dbo.fnHasScholarship;
DROP FUNCTION IF EXISTS dbo.fnStudentLabel;
GO

DROP TABLE IF EXISTS dbo.Students;
GO
CREATE TABLE dbo.Students (
 StudentId int IDENTITY PRIMARY KEY, FullName nvarchar(100) NOT NULL,
 StudyYear tinyint NOT NULL, Scholarship decimal(10,2) NOT NULL
);
INSERT dbo.Students(FullName,StudyYear,Scholarship) VALUES
(N'Иванов Иван',1,0),(N'Петров Пётр',1,0),
(N'Сидорова Анна',2,3000),(N'Смирнов Алексей',1,0);
GO
-- 1. Процедура возвращает результат SELECT в виде открытого курсора.

CREATE PROCEDURE dbo.uspGetStudentsCursor
    @ResultCursor CURSOR VARYING OUTPUT,
    @MinStudyYear tinyint = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET @ResultCursor = CURSOR FORWARD_ONLY STATIC READ_ONLY FOR
        SELECT StudentId, FullName, StudyYear, Scholarship
        FROM dbo.Students
        WHERE StudyYear >= @MinStudyYear
        ORDER BY StudentId;

    OPEN @ResultCursor;
END;
GO

-- Курсор передан вызывающему коду: читаем первую строку и освобождаем.
DECLARE @c CURSOR;
EXEC dbo.uspGetStudentsCursor @ResultCursor=@c OUTPUT;
FETCH NEXT FROM @c;
CLOSE @c;
DEALLOCATE @c;
GO

-- 2. Скалярная функция формирует дополнительный столбец

CREATE FUNCTION dbo.fnStudentLabel
    (@FullName nvarchar(100), @StudyYear tinyint)
RETURNS nvarchar(150)
AS
BEGIN
    RETURN CONCAT(@FullName, N' (курс ', @StudyYear, N')');
END;
GO

ALTER PROCEDURE dbo.uspGetStudentsCursor
    @ResultCursor CURSOR VARYING OUTPUT,
    @MinStudyYear tinyint = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET @ResultCursor = CURSOR FORWARD_ONLY STATIC READ_ONLY FOR
        SELECT StudentId, FullName, StudyYear, Scholarship,
               dbo.fnStudentLabel(FullName, StudyYear) AS StudentLabel
        FROM dbo.Students
        WHERE StudyYear >= @MinStudyYear
        ORDER BY StudentId;

    OPEN @ResultCursor;
END;
GO

-- 3. Вторая функция задаёт условие вывода сообщения: положительная стипендия.

CREATE FUNCTION dbo.fnHasScholarship (@Scholarship decimal(10, 2))
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN @Scholarship > 0 THEN 1 ELSE 0 END;
END;
GO

CREATE PROCEDURE dbo.uspPrintScholarshipStudents
    @MinStudyYear tinyint = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @StudentsCursor CURSOR;
    DECLARE @StudentId int, @FullName nvarchar(100), @StudyYear tinyint,
            @Scholarship decimal(10, 2), @StudentLabel nvarchar(150),
            @MatchedCount int = 0;

    BEGIN TRY
        EXEC dbo.uspGetStudentsCursor
            @ResultCursor = @StudentsCursor OUTPUT, @MinStudyYear = @MinStudyYear;

        FETCH NEXT FROM @StudentsCursor
            INTO @StudentId, @FullName, @StudyYear, @Scholarship, @StudentLabel;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            IF dbo.fnHasScholarship(@Scholarship) = 1
            BEGIN
                PRINT CONCAT(N'Студент #', @StudentId, N': ', @StudentLabel,
                             N'; стипендия = ', @Scholarship);
                SET @MatchedCount += 1;
            END;

            FETCH NEXT FROM @StudentsCursor
                INTO @StudentId, @FullName, @StudyYear, @Scholarship, @StudentLabel;
        END;
        CLOSE @StudentsCursor;
        DEALLOCATE @StudentsCursor;
        PRINT CONCAT(N'Количество студентов со стипендией: ', @MatchedCount);
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('variable', '@StudentsCursor') >= 0 CLOSE @StudentsCursor;
        IF CURSOR_STATUS('variable', '@StudentsCursor') >= -1 DEALLOCATE @StudentsCursor;
        THROW;
    END CATCH;
END;
GO

-- Сообщения находятся во вкладке «Сообщения», а не «Результаты».
PRINT N'3. Обход курсора и условный вывод сообщений';
EXEC dbo.uspPrintScholarshipStudents @MinStudyYear = 1;
GO

-- 4. Табличная функция формирует выборку с тем же вычисляемым столбцом.

CREATE FUNCTION dbo.fnStudents (@MinStudyYear tinyint)
RETURNS TABLE
AS
RETURN (
    SELECT StudentId, FullName, StudyYear, Scholarship,
           dbo.fnStudentLabel(FullName, StudyYear) AS StudentLabel
    FROM dbo.Students
    WHERE StudyYear >= @MinStudyYear
);
GO

-- Полная многооператорная форма
CREATE OR ALTER FUNCTION dbo.fnStudents_v2 (@MinStudyYear tinyint)
RETURNS @Result TABLE (
    StudentId int,
    FullName nvarchar(100),
    StudyYear tinyint,
    Scholarship decimal(10, 2),
    StudentLabel nvarchar(150)
)
AS
BEGIN
    INSERT INTO @Result (StudentId, FullName, StudyYear, Scholarship, StudentLabel)
    SELECT StudentId, FullName, StudyYear, Scholarship,
           dbo.fnStudentLabel(FullName, StudyYear)
    FROM dbo.Students
    WHERE StudyYear >= @MinStudyYear;

    RETURN;
END;
GO

ALTER PROCEDURE dbo.uspGetStudentsCursor
    @ResultCursor CURSOR VARYING OUTPUT,
    @MinStudyYear tinyint = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET @ResultCursor = CURSOR FORWARD_ONLY STATIC READ_ONLY FOR
        SELECT StudentId, FullName, StudyYear, Scholarship, StudentLabel
        FROM dbo.fnStudents(@MinStudyYear)
        ORDER BY StudentId;

    OPEN @ResultCursor;
END;
GO

-- Проверяем и табличную функцию, и курсор окончательной версии процедуры.
SELECT N'4. Прямой вызов табличной функции' AS Test,
       StudentId, FullName, StudyYear, Scholarship, StudentLabel
FROM dbo.fnStudents(2) ORDER BY StudentId;
GO

PRINT N'4. Процедура обхода работает и после изменения источника курсора';
EXEC dbo.uspPrintScholarshipStudents @MinStudyYear = 1;

-- Пустой курсор: цикл пропускается, сообщение сообщает о нуле совпадений.
PRINT N'4. Пустая выборка: студенты с шестого курса';
EXEC dbo.uspPrintScholarshipStudents @MinStudyYear = 6;
GO

SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS OpenTransactions;
GO
