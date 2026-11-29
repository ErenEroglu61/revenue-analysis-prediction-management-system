USE master;
GO
IF DB_ID(N'GelirAnalizDB') IS NULL
    CREATE DATABASE GelirAnalizDB;
GO
USE GelirAnalizDB;
GO

-- DDL 1

-- DDL 2
IF SCHEMA_ID(N'odev3') IS NULL
    EXEC(N'CREATE SCHEMA odev3');
GO

-- DDL 3
IF OBJECT_ID(N'odev3.DDL_Demo', N'U') IS NULL
BEGIN
    CREATE TABLE odev3.DDL_Demo
    (
        DemoID INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_DDL_Demo PRIMARY KEY,
        DemoName NVARCHAR(80) NOT NULL,
        DemoValue INT NOT NULL
            CONSTRAINT CK_DDL_Demo_Value CHECK (DemoValue >= 0),
        CreatedAt DATETIME2(0) NOT NULL
            CONSTRAINT DF_DDL_Demo_CreatedAt DEFAULT SYSDATETIME(),
        CONSTRAINT UQ_DDL_Demo_Name UNIQUE (DemoName)
    );
END;
GO

-- DDL 4
IF COL_LENGTH(N'dbo.PERSON', N'ProjectNote') IS NULL
    ALTER TABLE dbo.PERSON ADD ProjectNote NVARCHAR(150) NULL;
GO

-- DDL 5
IF COL_LENGTH(N'dbo.PERSON', N'ProjectNote') IS NOT NULL
    ALTER TABLE dbo.PERSON DROP COLUMN ProjectNote;
GO

-- DDL 6
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = N'CK_DDL_Demo_Value_Max'
      AND parent_object_id = OBJECT_ID(N'odev3.DDL_Demo')
)
    ALTER TABLE odev3.DDL_Demo
    ADD CONSTRAINT CK_DDL_Demo_Value_Max CHECK (DemoValue <= 1000000);
GO

-- DDL 7
IF EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = N'CK_DDL_Demo_Value_Max'
      AND parent_object_id = OBJECT_ID(N'odev3.DDL_Demo')
)
    ALTER TABLE odev3.DDL_Demo DROP CONSTRAINT CK_DDL_Demo_Value_Max;
GO

-- DDL 8
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'IX_PERSON_Age' AND object_id = OBJECT_ID(N'dbo.PERSON')
)
    CREATE INDEX IX_PERSON_Age ON dbo.PERSON(Age);
GO

-- DDL 9
CREATE OR ALTER VIEW dbo.vw_Odev3_IncomeSummary
AS
SELECT
    sr.RecordID,
    p.PersonID,
    p.Age,
    sr.SurveyYear,
    sr.DataSplit,
    CASE WHEN sr.IncomeOver50K = 1
         THEN N'50.000 $ ustu'
         ELSE N'50.000 $ ve alti'
    END AS IncomeGroup
FROM dbo.PERSON AS p
INNER JOIN dbo.SURVEY_RECORD AS sr ON sr.PersonID = p.PersonID;
GO

-- DDL 10
IF OBJECT_ID(N'odev3.Truncate_Demo', N'U') IS NOT NULL
    DROP TABLE odev3.Truncate_Demo;
CREATE TABLE odev3.Truncate_Demo
(
    DemoID INT NOT NULL,
    DemoText NVARCHAR(50) NULL
);
GO

-- DDL 11
TRUNCATE TABLE odev3.Truncate_Demo;
GO

-- DDL 12
DROP TABLE odev3.Truncate_Demo;
GO

