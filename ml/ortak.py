"""
ML scriptlerinin ortak parçaları: veritabanı bağlantısı, özellik listeleri, veri okuma.
Veri yalnızca dbo.vw_MLFeatures view'ından okunur (database/10_ml_nesneleri.sql).
"""

from __future__ import annotations

import sys
import warnings
from pathlib import Path

import pandas as pd
import pyodbc

ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "ml" / "modeller"          # eğitilmiş model dosyaları (.joblib, git'e eklenmez)
REPORT_PATH = ROOT / "reports" / "ml_model_raporu.md"

DEFAULT_SERVER = r"localhost\SQLEXPRESS"
DEFAULT_DATABASE = "GelirAnalizDB"

TARGET = "IncomeOver50K"
ID_COLS = ["RecordID", "DataSplit"]

# Sayısal özellikler (parasal olanlar doğrusal modelde log1p ile sıkıştırılır)
MONEY_COLS = ["WagePerHour", "CapitalGains", "CapitalLosses", "DividendsFromStocks"]
NUMERIC_COLS = ["Age", "WeeksWorkedInYear", "NumPersonsWorkedForEmp", "EducationLevel"] + MONEY_COLS

# İkili (0/1) türetilmiş özellikler
BINARY_COLS = ["IsEmployed", "FullYearWorker", "IsProfessionalOcc", "HasInvestment",
               "IsHouseholder", "JointFiler", "IsMarried"]

# Kategorik özellikler (lookup ID'leri + küçük kodlar)
CATEGORICAL_COLS = [
    "SexID", "RaceID", "HispanicOriginID", "MaritalStatusID", "EduEnrollmentID", "CitizenshipID",
    "BirthCountryID", "FatherBirthCountryID", "MotherBirthCountryID", "VetQuestionnaireAnswerID",
    "VeteransBenefits", "ClassOfWorkerID", "IndustryCode", "MajorIndustryID", "OccupationCode",
    "MajorOccupationID", "EmploymentStatusID", "UnemploymentReasonID", "LaborUnionAnswerID",
    "OwnBusinessSelfEmployed", "TaxFilerStatusID", "HouseholdDetailID", "HouseholdSummaryID",
    "FamilyUnder18ID", "LivedInHouseAnswerID", "PrevRegionID", "PrevStateID", "AgeGroup",
]

FEATURE_COLS = NUMERIC_COLS + BINARY_COLS + CATEGORICAL_COLS


def baglan(server: str = DEFAULT_SERVER, database: str = DEFAULT_DATABASE,
           autocommit: bool = True) -> pyodbc.Connection:
    drivers = [d for d in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server")
               if d in pyodbc.drivers()]
    if not drivers:
        sys.exit("SQL Server ODBC sürücüsü bulunamadı (ODBC Driver 17 veya 18 kurun).")
    cs = (f"DRIVER={{{drivers[0]}}};SERVER={server};DATABASE={database};"
          "Trusted_Connection=yes;TrustServerCertificate=yes;")
    return pyodbc.connect(cs, autocommit=autocommit)


def ozellikleri_oku(conn: pyodbc.Connection, where: str = "", params: tuple = ()) -> pd.DataFrame:
    """vw_MLFeatures'tan veri okur ve sütun tiplerini ayarlar."""
    cols = ", ".join(ID_COLS + [TARGET] + FEATURE_COLS)
    sql = f"SELECT {cols} FROM dbo.vw_MLFeatures {where} ORDER BY RecordID"
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", UserWarning)   # pandas: "only SQLAlchemy is supported" uyarısı
        df = pd.read_sql(sql, conn, params=list(params) if params else None)
    for c in NUMERIC_COLS + BINARY_COLS:
        df[c] = df[c].astype("float64")
    for c in CATEGORICAL_COLS:
        df[c] = df[c].astype(str)
    df[TARGET] = df[TARGET].astype("int8")
    return df
