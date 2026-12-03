-- Лабораторная №6. Создание таблиц: ключи, ограничения, значения по умолчанию.
-- База iu9-labs создана в лабораторной №5.
-- Повторный запуск удаляет и заново создаёт только перечисленные объекты lab6.

USE [iu9-labs];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
GO

IF SCHEMA_ID(N'lab6') IS NULL
    EXEC(N'CREATE SCHEMA [lab6] AUTHORIZATION [dbo];');
GO

-- Сначала зависимая таблица, затем родительская; последовательность после таблицы
DROP TABLE IF EXISTS lab6.Students;
DROP TABLE IF EXISTS lab6.GuidStudents;
DROP TABLE IF EXISTS lab6.SequenceStudents;
DROP TABLE IF EXISTS lab6.Groups;
DROP SEQUENCE IF EXISTS lab6.StudentIdSequence;
GO

-- 1. Первичный ключ IDENTITY и функции получения последнего значения

CREATE TABLE lab6.Students (
    StudentId int IDENTITY(1, 1) NOT NULL
        CONSTRAINT PK_Students PRIMARY KEY,
    FullName nvarchar(100) NOT NULL
);
GO

-- INSERT и SCOPE_IDENTITY должны находиться в одном пакете (без GO между ними)
INSERT INTO lab6.Students (FullName) VALUES (N'Иванов Иван');
SELECT N'1. Обычный INSERT' AS Test,
       SCOPE_IDENTITY() AS ScopeIdentity,
       @@IDENTITY AS SessionIdentity,
       IDENT_CURRENT(N'lab6.Students') AS TableIdentity;

-- Вложенный пакет: та же сессия, другая область видимости
EXEC sys.sp_executesql
    N'INSERT INTO lab6.Students (FullName) VALUES (N''Петров Пётр'');';
SELECT N'1. После вложенного INSERT' AS Test,
       SCOPE_IDENTITY() AS ScopeIdentity,
       @@IDENTITY AS SessionIdentity,
       IDENT_CURRENT(N'lab6.Students') AS TableIdentity;
GO

-- 2. Добавление полей с CHECK, DEFAULT и встроенными функциями.

ALTER TABLE lab6.Students ADD
    StudyYear tinyint NOT NULL
        CONSTRAINT DF_Students_StudyYear DEFAULT (1)
        CONSTRAINT CK_Students_StudyYear CHECK (StudyYear BETWEEN 1 AND 6),
    Scholarship decimal(10, 2) NOT NULL
        CONSTRAINT DF_Students_Scholarship DEFAULT (0)
        CONSTRAINT CK_Students_Scholarship CHECK (Scholarship >= 0),
    CreatedAt datetime2(0) NOT NULL
        CONSTRAINT DF_Students_CreatedAt DEFAULT (SYSDATETIME()),
    NameLength AS LEN(FullName);
GO

-- DEFAULT заполнил добавленные NOT NULL поля существующих строк
INSERT INTO lab6.Students (FullName, StudyYear, Scholarship)
VALUES (N'Сидорова Анна', 2, 3000);

-- Поля не указаны: используются DEFAULT; NameLength вычисляется из FullName.
INSERT INTO lab6.Students (FullName) VALUES (N'Смирнов Алексей');
SELECT N'2. Значения полей' AS Test, * FROM lab6.Students ORDER BY StudentId;

BEGIN TRY
    INSERT INTO lab6.Students (FullName, StudyYear) VALUES (N'Ошибка курса', 7);
    THROW 50001, N'CHECK курса не сработал.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 547 THROW;
    SELECT N'2. CHECK курса: ожидаемый отказ' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

BEGIN TRY
    INSERT INTO lab6.Students (FullName, Scholarship) VALUES (N'Ошибка стипендии', -1);
    THROW 50002, N'CHECK стипендии не сработал.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 547 THROW;
    SELECT N'2. CHECK стипендии: ожидаемый отказ' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
GO

-- 3. Первичный ключ на основе глобального уникального идентификатора(GUID)

CREATE TABLE lab6.GuidStudents (
    StudentId uniqueidentifier ROWGUIDCOL NOT NULL
        CONSTRAINT DF_GuidStudents_StudentId DEFAULT (NEWID())
        CONSTRAINT PK_GuidStudents PRIMARY KEY,
    FullName nvarchar(100) NOT NULL
);
GO

INSERT INTO lab6.GuidStudents (FullName)
VALUES (N'Иванов Иван'), (N'Петров Пётр');
SELECT N'3. GUID' AS Test, * FROM lab6.GuidStudents ORDER BY FullName;
GO

-- 4. Первичный ключ на основе последовательности.

CREATE SEQUENCE lab6.StudentIdSequence AS int
    START WITH 100 INCREMENT BY 1 NO CYCLE;
GO

CREATE TABLE lab6.SequenceStudents (
    StudentId int NOT NULL
        CONSTRAINT DF_SequenceStudents_StudentId
            DEFAULT (NEXT VALUE FOR lab6.StudentIdSequence)
        CONSTRAINT PK_SequenceStudents PRIMARY KEY,
    FullName nvarchar(100) NOT NULL
);
GO

INSERT INTO lab6.SequenceStudents (FullName)
VALUES (N'Иванов Иван'), (N'Петров Пётр');
SELECT N'4. Последовательность' AS Test, * FROM lab6.SequenceStudents ORDER BY StudentId;

-- Номер можно получить до INSERT. Он уже израсходован, хотя строки с ним нет.
SELECT N'4. Номер без вставки' AS Test,
       NEXT VALUE FOR lab6.StudentIdSequence AS ReservedId;
INSERT INTO lab6.SequenceStudents (FullName) VALUES (N'Сидорова Анна');
SELECT N'4. Пропуск номера' AS Test, * FROM lab6.SequenceStudents ORDER BY StudentId;
GO

-- 5. Две связанные таблицы и четыре правила ссылочной целостности.
-- Groups — родитель, Students — потомок. Меняем именно ключ родителя.
-- GroupId родителя не IDENTITY: его можно UPDATE-ить для проверки ON UPDATE.

CREATE TABLE lab6.Groups (
    GroupId int NOT NULL CONSTRAINT PK_Groups PRIMARY KEY,
    GroupName nvarchar(20) NOT NULL CONSTRAINT UQ_Groups_GroupName UNIQUE
);
INSERT INTO lab6.Groups (GroupId, GroupName)
VALUES (0, N'Без группы'), (10, N'ИУ9-31Б'), (20, N'ИУ9-32Б');
GO

-- Nullable нужно для SET NULL; DEFAULT 0 — для SET DEFAULT.
ALTER TABLE lab6.Students ADD
    GroupId int NULL CONSTRAINT DF_Students_GroupId DEFAULT (0) WITH VALUES;
GO

UPDATE lab6.Students SET GroupId = 10 WHERE StudentId IN (1, 2);
UPDATE lab6.Students SET GroupId = 20 WHERE StudentId = 3;
SELECT N'5. Исходные группы' AS Test, * FROM lab6.Groups ORDER BY GroupId;
SELECT N'5. Исходные студенты' AS Test, StudentId, FullName, GroupId
FROM lab6.Students ORDER BY StudentId;
GO

-- 5.1. NO ACTION: запрет изменения/удаления родителя при наличии ссылок.

ALTER TABLE lab6.Students ADD CONSTRAINT FK_Students_Groups
    FOREIGN KEY (GroupId) REFERENCES lab6.Groups (GroupId)
    ON DELETE NO ACTION ON UPDATE NO ACTION;
GO

BEGIN TRY
    UPDATE lab6.Students SET GroupId = 999 WHERE StudentId = 1;
    THROW 50003, N'Внешний ключ допустил несуществующую группу.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 547 THROW;
    SELECT N'5. FK: ожидаемый отказ задать неверную ссылку' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

BEGIN TRY
    UPDATE lab6.Groups SET GroupId = 11 WHERE GroupId = 10;
    THROW 50004, N'ON UPDATE NO ACTION не сработал.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 547 THROW;
    SELECT N'5.1. UPDATE NO ACTION: ожидаемый отказ' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

BEGIN TRY
    DELETE FROM lab6.Groups WHERE GroupId = 10;
    THROW 50005, N'ON DELETE NO ACTION не сработал.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 547 THROW;
    SELECT N'5.1. DELETE NO ACTION: ожидаемый отказ' AS Test,
           ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

SELECT N'5.1. Родитель не изменён' AS Test, * FROM lab6.Groups ORDER BY GroupId;
SELECT N'5.1. Потомки не изменены' AS Test, StudentId, FullName, GroupId
FROM lab6.Students ORDER BY StudentId;
GO

-- 5.2. CASCADE: при UPDATE меняются ссылки; при DELETE удаляются потомки.

ALTER TABLE lab6.Students DROP CONSTRAINT FK_Students_Groups;
ALTER TABLE lab6.Students ADD CONSTRAINT FK_Students_Groups
    FOREIGN KEY (GroupId) REFERENCES lab6.Groups (GroupId)
    ON DELETE CASCADE ON UPDATE CASCADE;
GO

BEGIN TRANSACTION;
UPDATE lab6.Groups SET GroupId = 11 WHERE GroupId = 10;
SELECT N'5.2. UPDATE CASCADE: у студентов 1, 2 группа 11' AS Test,
       s.StudentId, s.FullName, s.GroupId, g.GroupName
FROM lab6.Students AS s LEFT JOIN lab6.Groups AS g ON g.GroupId = s.GroupId
ORDER BY s.StudentId;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
DELETE FROM lab6.Groups WHERE GroupId = 10;
SELECT N'5.2. DELETE CASCADE: студентов 1, 2 нет' AS Test,
       StudentId, FullName, GroupId FROM lab6.Students ORDER BY StudentId;
SELECT N'5.2. Группа 10 удалена' AS Test, * FROM lab6.Groups ORDER BY GroupId;
ROLLBACK TRANSACTION;
GO

-- 5.3. SET NULL: потомки остаются, их внешний ключ становится NULL.

ALTER TABLE lab6.Students DROP CONSTRAINT FK_Students_Groups;
ALTER TABLE lab6.Students ADD CONSTRAINT FK_Students_Groups
    FOREIGN KEY (GroupId) REFERENCES lab6.Groups (GroupId)
    ON DELETE SET NULL ON UPDATE SET NULL;
GO

BEGIN TRANSACTION;
UPDATE lab6.Groups SET GroupId = 11 WHERE GroupId = 10;
SELECT N'5.3. UPDATE SET NULL: у студентов 1, 2 группа NULL' AS Test,
       StudentId, FullName, GroupId FROM lab6.Students ORDER BY StudentId;
SELECT N'5.3. Родитель получил ключ 11' AS Test, * FROM lab6.Groups ORDER BY GroupId;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
DELETE FROM lab6.Groups WHERE GroupId = 10;
SELECT N'5.3. DELETE SET NULL: у студентов 1, 2 группа NULL' AS Test,
       StudentId, FullName, GroupId FROM lab6.Students ORDER BY StudentId;
SELECT N'5.3. Группа 10 удалена' AS Test, * FROM lab6.Groups ORDER BY GroupId;
ROLLBACK TRANSACTION;
GO

-- 5.4. SET DEFAULT: потомки остаются, их внешний ключ становится 0.
-- Родительская строка Groups(0) обязательна: DEFAULT не отменяет проверку FK.

ALTER TABLE lab6.Students DROP CONSTRAINT FK_Students_Groups;
ALTER TABLE lab6.Students ADD CONSTRAINT FK_Students_Groups
    FOREIGN KEY (GroupId) REFERENCES lab6.Groups (GroupId)
    ON DELETE SET DEFAULT ON UPDATE SET DEFAULT;
GO

BEGIN TRANSACTION;
UPDATE lab6.Groups SET GroupId = 11 WHERE GroupId = 10;
SELECT N'5.4. UPDATE SET DEFAULT: у студентов 1, 2 группа 0' AS Test,
       StudentId, FullName, GroupId FROM lab6.Students ORDER BY StudentId;
SELECT N'5.4. Родитель получил ключ 11' AS Test, * FROM lab6.Groups ORDER BY GroupId;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
DELETE FROM lab6.Groups WHERE GroupId = 10;
SELECT N'5.4. DELETE SET DEFAULT: у студентов 1, 2 группа 0' AS Test,
       StudentId, FullName, GroupId FROM lab6.Students ORDER BY StudentId;
SELECT N'5.4. Группа 10 удалена' AS Test, * FROM lab6.Groups ORDER BY GroupId;
ROLLBACK TRANSACTION;
GO

-- Оставляем таблицы с исходными данными и правилом NO ACTION.
ALTER TABLE lab6.Students DROP CONSTRAINT FK_Students_Groups;
ALTER TABLE lab6.Students ADD CONSTRAINT FK_Students_Groups
    FOREIGN KEY (GroupId) REFERENCES lab6.Groups (GroupId)
    ON DELETE NO ACTION ON UPDATE NO ACTION;
GO

SELECT N'Итог: студенты' AS Test, * FROM lab6.Students ORDER BY StudentId;
SELECT N'Итог: группы' AS Test, * FROM lab6.Groups ORDER BY GroupId;
SELECT name, delete_referential_action_desc, update_referential_action_desc,
       is_disabled, is_not_trusted
FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID(N'lab6.Students');
SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS OpenTransactions;
GO
