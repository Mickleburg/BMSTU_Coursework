-- Лабораторная №5: операции с базой данных, файлами и схемами.

USE [master];
GO

-- 1. Создание базы с размерами файлов

CREATE DATABASE [iu9-labs]
ON PRIMARY (
    NAME = N'iu9_labs',
    FILENAME = N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQLLAB2025\MSSQL\DATA\iu9_labs.mdf',
    SIZE = 16MB, MAXSIZE = 256MB, FILEGROWTH = 8MB
)
LOG ON (
    NAME = N'iu9_labs_log',
    FILENAME = N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQLLAB2025\MSSQL\DATA\iu9_labs_log.ldf',
    SIZE = 8MB, MAXSIZE = 128MB, FILEGROWTH = 8MB
);
GO

SELECT name, type_desc, physical_name,
       size / 128.0 AS SizeMB,
       max_size / 128.0 AS MaxSizeMB,
       growth / 128.0 AS GrowthMB,
       is_percent_growth
FROM sys.master_files
WHERE database_id = DB_ID(N'iu9-labs');
GO

-- 2. Создание первой таблицы

USE [iu9-labs];
GO

CREATE TABLE dbo.Students (
    StudentId int NOT NULL CONSTRAINT PK_Students PRIMARY KEY CLUSTERED,
    FullName nvarchar(100) NOT NULL,
    GroupName nvarchar(20) NOT NULL
);
GO

SELECT SCHEMA_NAME(t.schema_id) AS SchemaName,
       t.name AS TableName, ds.name AS FilegroupName
FROM sys.tables AS t
JOIN sys.indexes AS i ON i.object_id = t.object_id AND i.index_id IN (0, 1)
JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
WHERE t.name = N'Students';
GO

-- 3. Добавление файловой группы и файла

ALTER DATABASE [iu9-labs] ADD FILEGROUP [LAB5_DATA];
GO

ALTER DATABASE [iu9-labs]
ADD FILE (
    NAME = N'iu9_labs_extra',
    FILENAME = N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQLLAB2025\MSSQL\DATA\iu9_labs_extra.ndf',
    SIZE = 8MB, MAXSIZE = 128MB, FILEGROWTH = 8MB
) TO FILEGROUP [LAB5_DATA];
GO

SELECT fg.name AS FilegroupName, f.name AS LogicalFileName,
       f.physical_name, f.size / 128.0 AS SizeMB
FROM sys.filegroups AS fg
JOIN sys.database_files AS f ON f.data_space_id = fg.data_space_id;
GO

-- 4. Файловая группа по умолчанию

ALTER DATABASE [iu9-labs] MODIFY FILEGROUP [LAB5_DATA] DEFAULT;
GO

SELECT name, is_default FROM sys.filegroups;
GO

-- 5. (*) Создание второй таблицы

CREATE TABLE dbo.Courses (
    CourseId int NOT NULL CONSTRAINT PK_Courses PRIMARY KEY CLUSTERED,
    Title nvarchar(100) NOT NULL,
    Credits int NOT NULL
);
GO

SELECT SCHEMA_NAME(t.schema_id) AS SchemaName,
       t.name AS TableName, ds.name AS FilegroupName
FROM sys.tables AS t
JOIN sys.indexes AS i ON i.object_id = t.object_id AND i.index_id IN (0, 1)
JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
WHERE t.name IN (N'Students', N'Courses');
GO

-- 6. (*) Удаление дополнительной файловой группы

-- Возвращаем PRIMARY по умолчанию, удаляем Courses, затем файл и группу.

ALTER DATABASE [iu9-labs] MODIFY FILEGROUP [PRIMARY] DEFAULT;
GO

DROP TABLE dbo.Courses;
GO

ALTER DATABASE [iu9-labs] REMOVE FILE [iu9_labs_extra];
GO

ALTER DATABASE [iu9-labs] REMOVE FILEGROUP [LAB5_DATA];
GO

SELECT name, is_default FROM sys.filegroups;
GO

SELECT name, type_desc, physical_name FROM sys.database_files;
GO

SELECT t.name AS TableName, ds.name AS FilegroupName
FROM sys.tables AS t
JOIN sys.indexes AS i ON i.object_id = t.object_id AND i.index_id IN (0, 1)
JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
WHERE t.name IN (N'Students', N'Courses');
GO

-- 7. Схема: создание, перенос таблицы, удаление

-- CREATE SCHEMA выполняется отдельным пакетом.

CREATE SCHEMA [study] AUTHORIZATION [dbo];
GO

ALTER SCHEMA [study] TRANSFER [dbo].[Students];
GO

SELECT SCHEMA_NAME(schema_id) AS SchemaName, name AS TableName
FROM sys.tables
WHERE name = N'Students';
GO

DROP TABLE [study].[Students];
GO

DROP SCHEMA [study];
GO

SELECT name FROM sys.schemas WHERE name = N'study';
GO

SELECT SCHEMA_NAME(schema_id) AS SchemaName, name AS TableName
FROM sys.tables
WHERE name IN (N'Students', N'Courses');
GO

