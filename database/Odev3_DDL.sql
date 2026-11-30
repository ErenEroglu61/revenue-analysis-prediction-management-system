USE master;
GO
-- DDL 1
IF DB_ID(N'GelirAnalizDB') IS NULL
    CREATE DATABASE GelirAnalizDB;
GO
USE GelirAnalizDB;
GO
-- DDL 2
IF SCHEMA_ID(N'odev3') IS NULL
    EXEC(N'CREATE SCHEMA odev3');
GO
-- DDL 3
IF OBJECT_ID(N'odev3.PERSON_DEMO', N'U') IS NULL
    CREATE TABLE odev3.PERSON_DEMO
    (
        PersonID INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_PERSON_DEMO PRIMARY KEY,
        Age      TINYINT NOT NULL CONSTRAINT CK_PERSON_DEMO_Age CHECK (Age BETWEEN 0 AND 120),
        SexID    TINYINT NOT NULL CONSTRAINT FK_PERSON_DEMO_SEX REFERENCES dbo.SEX (SexID)
    );
GO
-- DDL 4
IF OBJECT_ID(N'odev3.SURVEY_DEMO', N'U') IS NULL
    CREATE TABLE odev3.SURVEY_DEMO
    (
        RecordID      INT      NOT NULL IDENTITY(1,1) CONSTRAINT PK_SURVEY_DEMO PRIMARY KEY,
        PersonID      INT      NOT NULL CONSTRAINT UQ_SURVEY_DEMO_Person UNIQUE
                               CONSTRAINT FK_SURVEY_DEMO_PERSON REFERENCES odev3.PERSON_DEMO (PersonID) ON DELETE CASCADE,
        SurveyYear    SMALLINT NOT NULL CONSTRAINT CK_SURVEY_DEMO_Year CHECK (SurveyYear IN (1994, 1995)),
        IncomeOver50K BIT      NOT NULL
    );
GO
-- DDL 5
IF OBJECT_ID(N'odev3.FINANCE_DEMO', N'U') IS NULL
    CREATE TABLE odev3.FINANCE_DEMO
    (
        PersonID     INT NOT NULL CONSTRAINT PK_FINANCE_DEMO PRIMARY KEY
                         CONSTRAINT FK_FINANCE_DEMO_PERSON REFERENCES odev3.PERSON_DEMO (PersonID) ON DELETE CASCADE,
        WagePerHour  INT NOT NULL CONSTRAINT DF_FINANCE_DEMO_Wage  DEFAULT 0,
        CapitalGains INT NOT NULL CONSTRAINT DF_FINANCE_DEMO_Gains DEFAULT 0
    );
GO
-- DDL 6
IF COL_LENGTH(N'odev3.PERSON_DEMO', N'ProjectNote') IS NULL
    ALTER TABLE odev3.PERSON_DEMO ADD ProjectNote NVARCHAR(150) NULL;
GO
-- DDL 7
IF COL_LENGTH(N'odev3.PERSON_DEMO', N'ProjectNote') IS NOT NULL
    ALTER TABLE odev3.PERSON_DEMO DROP COLUMN ProjectNote;
GO
-- DDL 8
IF OBJECT_ID(N'odev3.DDL_Demo', N'U') IS NULL
    CREATE TABLE odev3.DDL_Demo
    (
        DemoID    INT NOT NULL IDENTITY(1,1) CONSTRAINT PK_DDL_Demo PRIMARY KEY,
        DemoValue INT NOT NULL
    );
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = N'CK_DDL_Demo_Value_Max' AND parent_object_id = OBJECT_ID(N'odev3.DDL_Demo'))
    ALTER TABLE odev3.DDL_Demo ADD CONSTRAINT CK_DDL_Demo_Value_Max CHECK (DemoValue <= 1000000);
GO
-- DDL 9
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE name = N'CK_DDL_Demo_Value_Max' AND parent_object_id = OBJECT_ID(N'odev3.DDL_Demo'))
    ALTER TABLE odev3.DDL_Demo DROP CONSTRAINT CK_DDL_Demo_Value_Max;
GO
-- DDL 10
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = N'IX_PERSON_Age' AND object_id = OBJECT_ID(N'odev3.PERSON_DEMO'))
    CREATE INDEX IX_PERSON_Age ON odev3.PERSON_DEMO (Age);
GO
-- DDL 11
CREATE OR ALTER VIEW dbo.vw_Odev3_IncomeSummary
AS
SELECT
    sr.RecordID,
    p.PersonID,
    p.Age,
    sr.SurveyYear,
    CASE WHEN sr.IncomeOver50K = 1
         THEN N'50.000 $ ustu'
         ELSE N'50.000 $ ve alti'
    END AS IncomeGroup
FROM dbo.PERSON AS p
INNER JOIN dbo.SURVEY_RECORD AS sr ON sr.PersonID = p.PersonID;
GO
-- DDL 12
IF OBJECT_ID(N'odev3.Truncate_Demo', N'U') IS NULL
    CREATE TABLE odev3.Truncate_Demo
    (
        DemoID   INT          NOT NULL,
        DemoText NVARCHAR(50) NULL
    );
INSERT INTO odev3.Truncate_Demo (DemoID, DemoText) VALUES (1, N'a'), (2, N'b');
TRUNCATE TABLE odev3.Truncate_Demo;
GO
-- DDL 13
IF OBJECT_ID(N'odev3.Truncate_Demo', N'U') IS NOT NULL
    DROP TABLE odev3.Truncate_Demo;
GO