# ML Model Raporu (Adım 10)

_Otomatik üretildi: `python ml/model_egit.py` · 2026-12-12 21:58_

## Veri

| | Kayıt | 50K üstü oranı |
|---|---|---|
| train | 196,294 | 6.31% |
| test | 98,879 | 6.26% |

Kaynak: `dbo.vw_MLFeatures` · 43 özellik (8 sayısal, 7 ikili türetilmiş, 28 kategorik). `InstanceWeight`, `SurveyYear` ve MIGRATION sütunları modele girmez.

## Test kümesi sonuçları

| Model | ModelID | ROC-AUC | PR-AUC | F1 | Precision | Recall | Accuracy | Bal. Acc. | Eşik | Süre (sn) |
|---|---|---|---|---|---|---|---|---|---|---|
| lojistik_regresyon | 1 | 0.9445 | 0.6026 | 0.5707 | 0.5141 | 0.6413 | 0.9396 | 0.8004 | 0.832 | 10 |
| random_forest | 2 | 0.9482 | 0.6251 | 0.5791 | 0.5370 | 0.6284 | 0.9428 | 0.7961 | 0.710 | 36 |
| hist_gradient_boosting | 3 | 0.9553 | 0.6821 | 0.6258 | 0.6018 | 0.6518 | 0.9512 | 0.8115 | 0.845 | 7 |

## Train ve test karşılaştırması (aşırı öğrenme kontrolü)

| Model | Train ROC-AUC | Test ROC-AUC | Train PR-AUC | Test PR-AUC | Train F1 | Test F1 |
|---|---|---|---|---|---|---|
| lojistik_regresyon | 0.9449 | 0.9445 | 0.6016 | 0.6026 | 0.5698 | 0.5707 |
| random_forest | 0.9752 | 0.9482 | 0.7480 | 0.6251 | 0.6754 | 0.5791 |
| hist_gradient_boosting | 0.9683 | 0.9553 | 0.7269 | 0.6821 | 0.6580 | 0.6258 |

## Karışıklık matrisleri (test)

| Model | TP | FP | TN | FN |
|---|---|---|---|---|
| lojistik_regresyon | 3,967 | 3,749 | 88,944 | 2,219 |
| random_forest | 3,887 | 3,352 | 89,341 | 2,299 |
| hist_gradient_boosting | 4,032 | 2,668 | 90,025 | 2,154 |

Aynı matris veritabanından: `EXEC dbo.sp_ConfusionMatrix @ModelID = <id>;`

## Özellik önemi – hist_gradient_boosting

Permütasyon önemi: özelliğin değerleri karıştırıldığında test PR-AUC'sindeki ortalama düşüş (30.000 kayıtlık örneklem, 3 tekrar).

| # | Özellik | PR-AUC düşüşü | Std |
|---|---|---|---|
| 1 | `Age` | 0.1578 | 0.0030 |
| 2 | `EducationLevel` | 0.0925 | 0.0010 |
| 3 | `WeeksWorkedInYear` | 0.0795 | 0.0017 |
| 4 | `OccupationCode` | 0.0689 | 0.0024 |
| 5 | `TaxFilerStatusID` | 0.0644 | 0.0019 |
| 6 | `CapitalGains` | 0.0617 | 0.0055 |
| 7 | `SexID` | 0.0560 | 0.0008 |
| 8 | `NumPersonsWorkedForEmp` | 0.0290 | 0.0021 |
| 9 | `HouseholdDetailID` | 0.0272 | 0.0018 |
| 10 | `CapitalLosses` | 0.0205 | 0.0002 |
| 11 | `DividendsFromStocks` | 0.0184 | 0.0007 |
| 12 | `HasInvestment` | 0.0165 | 0.0009 |
| 13 | `IndustryCode` | 0.0135 | 0.0007 |
| 14 | `ClassOfWorkerID` | 0.0050 | 0.0005 |
| 15 | `WagePerHour` | 0.0043 | 0.0006 |

## Notlar

- Sınıflar dengesiz olduğu için accuracy tek başına anlamlı değildir: her kişiye "50K altı" diyen model bile test'te 93.74% accuracy alır. Karşılaştırma PR-AUC ve F1 ile yapılır.
- Karar eşiği test kümesine bakılmadan, train içinden ayrılan doğrulama parçasında seçildi.
- Sonuçlar veritabanında: `SELECT * FROM dbo.vw_ModelComparison ORDER BY DataSplit, pr_auc DESC;`
