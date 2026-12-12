/* ============================================================================
   10 - ML entegrasyonu: özellik view'ı ve tahmin yönetimi nesneleri
   Ön koşul: 01-03 + ETL (08) çalışmış olmalı.

   Nesneler:
     dbo.fn_AgeGroup            Yaşı yaş grubuna çevirir (skaler fonksiyon)
     dbo.vw_MLFeatures          Modelin girdisi: kayıt başına 1 satır, lookup ID'leri + türetilmiş özellikler
     dbo.vw_ModelComparison     Modellerin test/train metrikleri yan yana (PIVOT)
     dbo.vw_PredictionDetail    Tahmin + gerçek değer + doğru/yanlış sınıfı (TP/FP/TN/FN)
     dbo.sp_ConfusionMatrix     Bir modelin karışıklık matrisi ve eşikten türetilen metrikler
     dbo.sp_ModelSegmentReport  Bir modelin performansı segment bazında (eğitim, yaş grubu, cinsiyet ...)
     dbo.sp_DeleteModel         Bir modeli metrikleri ve tahminleriyle siler (TRY...CATCH + transaction)

   ML scriptleri (ml/model_egit.py, ml/tahmin_yap.py) veriyi yalnızca vw_MLFeatures'tan okur.
   ============================================================================ */
USE GelirAnalizDB;
GO

/* ---------------------------------------------------------------------------
   fn_AgeGroup: analysis/turetilmis_ozellikler.py içindeki AGE_BINS ile aynı sınırlar
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_AgeGroup (@Age TINYINT)
RETURNS VARCHAR(5)
WITH SCHEMABINDING
AS
BEGIN
    RETURN CASE
        WHEN @Age <= 17 THEN '0-17'
        WHEN @Age <= 24 THEN '18-24'
        WHEN @Age <= 34 THEN '25-34'
        WHEN @Age <= 44 THEN '35-44'
        WHEN @Age <= 54 THEN '45-54'
        WHEN @Age <= 64 THEN '55-64'
        ELSE '65+'
    END;
END;
GO

/* ---------------------------------------------------------------------------
   vw_MLFeatures
   - Kategorik sütunlar lookup ID'si olarak gelir (model tarafında one-hot / kategori kodlanır).
   - Türetilmiş 9 özellik SQL'de hesaplanır (Python'daki tanımlarla birebir aynı).
   - Modele girmeyen sütunlar: InstanceWeight (nüfus ağırlığı), SurveyYear (anket yılı),
     MIGRATION sütunları (1995 kayıtlarında yapısal olarak boş).
   - Bilinmeyen ülke / eyalet (NULL) 0 olarak kodlanır: "bilinmiyor" ayrı bir kategori olur.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_MLFeatures
AS
SELECT
    s.RecordID,
    s.DataSplit,
    CAST(s.IncomeOver50K AS TINYINT)          AS IncomeOver50K,          -- hedef
    -- sayısal
    p.Age,
    e.WeeksWorkedInYear,
    e.NumPersonsWorkedForEmp,
    f.WagePerHour,
    f.CapitalGains,
    f.CapitalLosses,
    f.DividendsFromStocks,
    ed.EducationLevel,
    -- kategorik (lookup ID)
    p.SexID,
    p.RaceID,
    p.HispanicOriginID,
    p.MaritalStatusID,
    p.EduEnrollmentID,
    p.CitizenshipID,
    ISNULL(p.BirthCountryID, 0)               AS BirthCountryID,
    ISNULL(p.FatherBirthCountryID, 0)         AS FatherBirthCountryID,
    ISNULL(p.MotherBirthCountryID, 0)         AS MotherBirthCountryID,
    p.VetQuestionnaireAnswerID,
    p.VeteransBenefits,
    e.ClassOfWorkerID,
    e.IndustryCode,
    i.MajorIndustryID,
    e.OccupationCode,
    o.MajorOccupationID,
    e.EmploymentStatusID,
    e.UnemploymentReasonID,
    e.LaborUnionAnswerID,
    e.OwnBusinessSelfEmployed,
    f.TaxFilerStatusID,
    h.HouseholdDetailID,
    h.HouseholdSummaryID,
    h.FamilyUnder18ID,
    r.LivedInHouseAnswerID,
    r.PrevRegionID,
    ISNULL(r.PrevStateID, 0)                  AS PrevStateID,
    -- türetilmiş özellikler
    dbo.fn_AgeGroup(p.Age)                    AS AgeGroup,
    CAST(CASE WHEN e.WeeksWorkedInYear > 0  THEN 1 ELSE 0 END AS TINYINT) AS IsEmployed,
    CAST(CASE WHEN e.WeeksWorkedInYear = 52 THEN 1 ELSE 0 END AS TINYINT) AS FullYearWorker,
    CAST(CASE WHEN mo.OccupationName IN (N'Professional specialty', N'Executive admin and managerial')
              THEN 1 ELSE 0 END AS TINYINT)                               AS IsProfessionalOcc,
    CAST(CASE WHEN f.CapitalGains > 0 OR f.CapitalLosses > 0 OR f.DividendsFromStocks > 0
              THEN 1 ELSE 0 END AS TINYINT)                               AS HasInvestment,
    CAST(CASE WHEN hs.SummaryName = N'Householder' THEN 1 ELSE 0 END AS TINYINT) AS IsHouseholder,
    CAST(CASE WHEN tf.StatusName LIKE N'Joint%'   THEN 1 ELSE 0 END AS TINYINT) AS JointFiler,
    CAST(CASE WHEN ms.StatusName LIKE N'Married%' THEN 1 ELSE 0 END AS TINYINT) AS IsMarried
FROM dbo.SURVEY_RECORD          s
JOIN dbo.PERSON                 p  ON p.PersonID  = s.PersonID
JOIN dbo.EMPLOYMENT             e  ON e.PersonID  = p.PersonID
JOIN dbo.FINANCE                f  ON f.PersonID  = p.PersonID
JOIN dbo.HOUSEHOLD              h  ON h.PersonID  = p.PersonID
JOIN dbo.RESIDENCE              r  ON r.PersonID  = p.PersonID
JOIN dbo.EDUCATION              ed ON ed.EducationID = p.EducationID
JOIN dbo.INDUSTRY               i  ON i.IndustryCode = e.IndustryCode
JOIN dbo.OCCUPATION             o  ON o.OccupationCode = e.OccupationCode
JOIN dbo.MAJOR_OCCUPATION       mo ON mo.MajorOccupationID = o.MajorOccupationID
JOIN dbo.HOUSEHOLD_SUMMARY      hs ON hs.HouseholdSummaryID = h.HouseholdSummaryID
JOIN dbo.TAX_FILER_STATUS       tf ON tf.TaxFilerStatusID = f.TaxFilerStatusID
JOIN dbo.MARITAL_STATUS         ms ON ms.MaritalStatusID = p.MaritalStatusID;
GO

/* ---------------------------------------------------------------------------
   vw_ModelComparison: her model için tek satır, metrikler sütun (PIVOT)
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_ModelComparison
AS
SELECT pv.ModelID, pv.ModelName, pv.Algorithm, pv.TrainedAt, pv.DataSplit,
       pv.roc_auc, pv.pr_auc, pv.f1, pv.[precision], pv.recall, pv.accuracy, pv.balanced_acc
FROM (
    SELECT m.ModelID, m.ModelName, m.Algorithm, m.TrainedAt, mm.DataSplit, mm.MetricName, mm.MetricValue
    FROM dbo.ML_MODEL m
    JOIN dbo.MODEL_METRIC mm ON mm.ModelID = m.ModelID
) src
PIVOT (MAX(MetricValue) FOR MetricName IN
       (roc_auc, pr_auc, f1, [precision], recall, accuracy, balanced_acc)) pv;
GO

/* ---------------------------------------------------------------------------
   vw_PredictionDetail: tahmin ile gerçek değeri yan yana koyar
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_PredictionDetail
AS
SELECT pr.PredictionID,
       pr.ModelID,
       m.ModelName,
       pr.RecordID,
       s.PersonID,
       s.DataSplit,
       pr.PredictedProbability,
       pr.PredictedLabel,
       s.IncomeOver50K                                    AS ActualLabel,
       CASE WHEN pr.PredictedLabel = 1 AND s.IncomeOver50K = 1 THEN 'TP'
            WHEN pr.PredictedLabel = 1 AND s.IncomeOver50K = 0 THEN 'FP'
            WHEN pr.PredictedLabel = 0 AND s.IncomeOver50K = 0 THEN 'TN'
            ELSE 'FN' END                                 AS Outcome,
       pr.PredictedAt
FROM dbo.PREDICTION    pr
JOIN dbo.ML_MODEL      m ON m.ModelID  = pr.ModelID
JOIN dbo.SURVEY_RECORD s ON s.RecordID = pr.RecordID;
GO

/* ---------------------------------------------------------------------------
   sp_ConfusionMatrix: PREDICTION tablosundaki etiketlerden karışıklık matrisi.
   Python'un MODEL_METRIC'e yazdığı precision / recall / f1 değerleriyle aynı çıkmalıdır.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ConfusionMatrix
    @ModelID   INT,
    @DataSplit VARCHAR(5) = 'test'
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.ML_MODEL WHERE ModelID = @ModelID)
    BEGIN
        RAISERROR(N'ModelID %d bulunamadı.', 16, 1, @ModelID);
        RETURN;
    END;

    WITH c AS (
        SELECT SUM(CASE WHEN Outcome = 'TP' THEN 1 ELSE 0 END) AS TP,
               SUM(CASE WHEN Outcome = 'FP' THEN 1 ELSE 0 END) AS FP,
               SUM(CASE WHEN Outcome = 'TN' THEN 1 ELSE 0 END) AS TN,
               SUM(CASE WHEN Outcome = 'FN' THEN 1 ELSE 0 END) AS FN
        FROM dbo.vw_PredictionDetail
        WHERE ModelID = @ModelID AND DataSplit = @DataSplit
    )
    SELECT @ModelID AS ModelID, @DataSplit AS DataSplit, TP, FP, TN, FN,
           TP + FP + TN + FN                                                    AS Toplam,
           CAST(1.0 * TP / NULLIF(TP + FP, 0) AS DECIMAL(6,4))                  AS [Precision],
           CAST(1.0 * TP / NULLIF(TP + FN, 0) AS DECIMAL(6,4))                  AS Recall,
           CAST(2.0 * TP / NULLIF(2 * TP + FP + FN, 0) AS DECIMAL(6,4))         AS F1,
           CAST(1.0 * (TP + TN) / NULLIF(TP + FP + TN + FN, 0) AS DECIMAL(6,4)) AS Accuracy
    FROM c;
END;
GO

/* ---------------------------------------------------------------------------
   sp_ModelSegmentReport: model hangi grupta iyi / kötü tahmin ediyor?
   @Segment: 'education' | 'age_group' | 'sex' | 'major_occupation'
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ModelSegmentReport
    @ModelID   INT,
    @Segment   VARCHAR(20) = 'age_group',
    @DataSplit VARCHAR(5)  = 'test'
AS
BEGIN
    SET NOCOUNT ON;

    IF @Segment NOT IN ('education', 'age_group', 'sex', 'major_occupation')
    BEGIN
        RAISERROR(N'Geçersiz segment. Seçenekler: education, age_group, sex, major_occupation', 16, 1);
        RETURN;
    END;

    WITH d AS (
        SELECT CASE @Segment
                   WHEN 'education'        THEN ed.EducationName
                   WHEN 'age_group'        THEN dbo.fn_AgeGroup(p.Age)
                   WHEN 'sex'              THEN sx.SexName
                   WHEN 'major_occupation' THEN mo.OccupationName
               END                       AS Segment,
               pd.ActualLabel, pd.PredictedLabel, pd.PredictedProbability, pd.Outcome
        FROM dbo.vw_PredictionDetail pd
        JOIN dbo.PERSON           p  ON p.PersonID = pd.PersonID
        JOIN dbo.EDUCATION        ed ON ed.EducationID = p.EducationID
        JOIN dbo.SEX              sx ON sx.SexID = p.SexID
        JOIN dbo.EMPLOYMENT       e  ON e.PersonID = p.PersonID
        JOIN dbo.OCCUPATION       o  ON o.OccupationCode = e.OccupationCode
        JOIN dbo.MAJOR_OCCUPATION mo ON mo.MajorOccupationID = o.MajorOccupationID
        WHERE pd.ModelID = @ModelID AND pd.DataSplit = @DataSplit
    )
    SELECT Segment,
           COUNT(*)                                                              AS KayitSayisi,
           CAST(AVG(CAST(ActualLabel AS FLOAT))    AS DECIMAL(6,4))              AS GercekOran,
           CAST(AVG(CAST(PredictedLabel AS FLOAT)) AS DECIMAL(6,4))              AS TahminOrani,
           CAST(AVG(CAST(PredictedProbability AS FLOAT)) AS DECIMAL(6,4))        AS OrtOlasilik,
           CAST(1.0 * SUM(CASE WHEN Outcome = 'TP' THEN 1 ELSE 0 END)
                / NULLIF(SUM(CASE WHEN Outcome IN ('TP', 'FN') THEN 1 ELSE 0 END), 0) AS DECIMAL(6,4)) AS Recall,
           CAST(1.0 * SUM(CASE WHEN Outcome = 'TP' THEN 1 ELSE 0 END)
                / NULLIF(SUM(CASE WHEN Outcome IN ('TP', 'FP') THEN 1 ELSE 0 END), 0) AS DECIMAL(6,4)) AS [Precision],
           CAST(1.0 * SUM(CASE WHEN Outcome IN ('TP', 'TN') THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,4)) AS Accuracy
    FROM d
    GROUP BY Segment
    ORDER BY Segment;
END;
GO

/* ---------------------------------------------------------------------------
   sp_DeleteModel: modeli siler. FK'lar ON DELETE CASCADE olduğu için metrik ve
   tahminler de silinir; işlem tek transaction içindedir.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_DeleteModel
    @ModelID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @Metrik INT = (SELECT COUNT(*) FROM dbo.MODEL_METRIC WHERE ModelID = @ModelID);
        DECLARE @Tahmin INT = (SELECT COUNT(*) FROM dbo.PREDICTION   WHERE ModelID = @ModelID);

        DELETE FROM dbo.ML_MODEL WHERE ModelID = @ModelID;
        IF @@ROWCOUNT = 0
            THROW 50001, N'Silinecek model bulunamadı.', 1;

        COMMIT TRANSACTION;
        SELECT @ModelID AS SilinenModelID, @Metrik AS SilinenMetrik, @Tahmin AS SilinenTahmin;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

PRINT N'10: ML nesneleri oluşturuldu (fn_AgeGroup, 3 view, 3 stored procedure).';
GO

/* ---------------------------------------------------------------------------
   Örnek kullanım (ml/model_egit.py çalıştıktan sonra)
   ---------------------------------------------------------------------------
SELECT TOP 10 * FROM dbo.vw_MLFeatures;
SELECT * FROM dbo.vw_ModelComparison WHERE DataSplit = 'test' ORDER BY pr_auc DESC;
EXEC dbo.sp_ConfusionMatrix @ModelID = 1;
EXEC dbo.sp_ModelSegmentReport @ModelID = 1, @Segment = 'education';
SELECT TOP 20 * FROM dbo.vw_PredictionDetail WHERE ModelID = 1 AND Outcome = 'FN'
ORDER BY PredictedProbability;
*/
