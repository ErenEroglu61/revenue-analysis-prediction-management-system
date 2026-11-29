USE GelirAnalizDB;
GO

-- DML 1
SELECT TOP (20) PersonID, Age, SexID, EducationID
FROM dbo.PERSON
ORDER BY PersonID;
GO

-- DML 2
SELECT PersonID, Age
FROM dbo.PERSON
WHERE Age >= 40
ORDER BY Age DESC;
GO

-- DML 3
SELECT DISTINCT EducationID
FROM dbo.PERSON
ORDER BY EducationID;
GO

-- DML 4
SELECT sr.RecordID, p.PersonID, p.Age, sr.SurveyYear, sr.IncomeOver50K
FROM dbo.SURVEY_RECORD AS sr
JOIN dbo.PERSON AS p ON p.PersonID = sr.PersonID
WHERE sr.IncomeOver50K = 1
ORDER BY p.Age DESC;
GO

-- DML 5
SELECT p.PersonID, p.Age, e.EducationName, sr.IncomeOver50K
FROM dbo.PERSON AS p
JOIN dbo.EDUCATION AS e ON e.EducationID = p.EducationID
JOIN dbo.SURVEY_RECORD AS sr ON sr.PersonID = p.PersonID
ORDER BY e.EducationLevel, p.Age;
GO

-- DML 6
BEGIN TRANSACTION;
INSERT INTO dbo.ML_MODEL (ModelName, Algorithm, Hyperparameters)
VALUES (N'Odev3_Demo_LogisticRegression', N'Logistic Regression',
        N'{"C":1.0,"class_weight":"balanced"}');
SELECT ModelID, ModelName, Algorithm, TrainedAt
FROM dbo.ML_MODEL
WHERE ModelName = N'Odev3_Demo_LogisticRegression';
ROLLBACK TRANSACTION;
GO

-- DML 7
BEGIN TRANSACTION;
DECLARE @DemoModelID INT;
INSERT INTO dbo.ML_MODEL (ModelName, Algorithm)
VALUES (N'Odev3_Demo_RandomForest', N'Random Forest');
SET @DemoModelID = SCOPE_IDENTITY();

INSERT INTO dbo.MODEL_METRIC (ModelID, DataSplit, MetricName, MetricValue)
VALUES (@DemoModelID, 'test', 'roc_auc', 0.9125);

SELECT m.ModelName, mm.DataSplit, mm.MetricName, mm.MetricValue
FROM dbo.ML_MODEL AS m
JOIN dbo.MODEL_METRIC AS mm ON mm.ModelID = m.ModelID
WHERE m.ModelID = @DemoModelID;
ROLLBACK TRANSACTION;
GO

-- DML 8
BEGIN TRANSACTION;
INSERT INTO dbo.ML_MODEL (ModelName, Algorithm)
VALUES (N'Odev3_Demo_Model_Before', N'Decision Tree');
DECLARE @UpdateModelID INT = SCOPE_IDENTITY();

UPDATE dbo.ML_MODEL
SET ModelName = N'Odev3_Demo_Model_After'
WHERE ModelID = @UpdateModelID;

SELECT ModelID, ModelName, Algorithm
FROM dbo.ML_MODEL
WHERE ModelID = @UpdateModelID;
ROLLBACK TRANSACTION;
GO

-- DML 9
BEGIN TRANSACTION;
DECLARE @DeleteModelID INT;
INSERT INTO dbo.ML_MODEL (ModelName, Algorithm)
VALUES (N'Odev3_Demo_Delete', N'Naive Bayes');
SET @DeleteModelID = SCOPE_IDENTITY();

INSERT INTO dbo.MODEL_METRIC (ModelID, DataSplit, MetricName, MetricValue)
VALUES (@DeleteModelID, 'test', 'f1', 0.7800);

DELETE FROM dbo.MODEL_METRIC
WHERE ModelID = @DeleteModelID
  AND MetricName = 'f1';

SELECT COUNT(*) AS RemainingMetricCount
FROM dbo.MODEL_METRIC
WHERE ModelID = @DeleteModelID
  AND MetricName = 'f1';
ROLLBACK TRANSACTION;
GO

-- DML 10
SELECT
    CASE WHEN IncomeOver50K = 1 THEN N'50.000 $ ustu'
         ELSE N'50.000 $ ve alti' END AS IncomeGroup,
    COUNT(*) AS RecordCount
FROM dbo.SURVEY_RECORD
GROUP BY IncomeOver50K
ORDER BY IncomeOver50K;
GO

-- DML 11
SELECT m.ModelName, mm.MetricName, mm.MetricValue
FROM dbo.ML_MODEL AS m
JOIN dbo.MODEL_METRIC AS mm ON mm.ModelID = m.ModelID
WHERE mm.DataSplit = 'test'
ORDER BY mm.MetricValue DESC;
GO

-- DML 12
BEGIN TRANSACTION;
DECLARE @PersonID INT;

INSERT INTO dbo.PERSON
(
    Age, SexID, RaceID, HispanicOriginID, MaritalStatusID,
    EducationID, EduEnrollmentID, CitizenshipID,
    BirthCountryID, FatherBirthCountryID, MotherBirthCountryID,
    VetQuestionnaireAnswerID, VeteransBenefits
)
VALUES
(
    30, 1, 5, 1, 5, 10, 3, 5,
    40, 40, 40, 2, 0
);
SET @PersonID = SCOPE_IDENTITY();

INSERT INTO dbo.SURVEY_RECORD
(PersonID, SurveyYear, DataSplit, InstanceWeight, IncomeOver50K)
VALUES (@PersonID, 1994, 'train', 1000.00, 0);

DELETE FROM dbo.PERSON
WHERE PersonID = @PersonID;

SELECT COUNT(*) AS RemainingPersonCount
FROM dbo.PERSON
WHERE PersonID = @PersonID;
ROLLBACK TRANSACTION;
GO
