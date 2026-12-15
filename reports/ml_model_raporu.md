# ML Model Raporu (Adım 10)

_Otomatik üretildi: `python ml/model_egit.py` · 2026-12-15 09:25_

## Veri

| | Kayıt | 50K üstü oranı |
|---|---|---|
| train | 196,294 | 6.31% |
| test | 98,879 | 6.26% |

Kaynak: `dbo.vw_MLFeatures` · 43 özellik (8 sayısal, 7 ikili türetilmiş, 28 kategorik). `InstanceWeight`, `SurveyYear` ve MIGRATION sütunları modele girmez.

## Test kümesi sonuçları

| Model | ModelID | ROC-AUC | PR-AUC | F1 | Precision | Recall | Accuracy | Bal. Acc. | Eşik | Süre (sn) |
|---|---|---|---|---|---|---|---|---|---|---|
| lightgbm | 1 | 0.9564 | 0.6920 | 0.6311 | 0.6324 | 0.6298 | 0.9539 | 0.8027 | 0.864 | 90 |
| xgboost | 2 | 0.9562 | 0.6914 | 0.6270 | 0.6541 | 0.6020 | 0.9552 | 0.7904 | 0.871 | 134 |
| adaboost | 3 | 0.8889 | 0.3378 | 0.4180 | 0.5011 | 0.3586 | 0.9375 | 0.6674 | 0.881 | 229 |
| karar_agaci | 4 | 0.9324 | 0.5807 | 0.5650 | 0.5485 | 0.5826 | 0.9439 | 0.7753 | 0.864 | 84 |
| extra_trees | 5 | 0.9447 | 0.6066 | 0.5649 | 0.5214 | 0.6164 | 0.9406 | 0.7893 | 0.741 | 919 |

## Train ve test karşılaştırması (aşırı öğrenme kontrolü)

| Model | Train ROC-AUC | Test ROC-AUC | Train PR-AUC | Test PR-AUC | Train F1 | Test F1 |
|---|---|---|---|---|---|---|
| lightgbm | 0.9722 | 0.9564 | 0.7416 | 0.6920 | 0.6614 | 0.6311 |
| xgboost | 0.9736 | 0.9562 | 0.7556 | 0.6914 | 0.6703 | 0.6270 |
| adaboost | 0.8868 | 0.8889 | 0.3356 | 0.3378 | 0.4181 | 0.4180 |
| karar_agaci | 0.9512 | 0.9324 | 0.6193 | 0.5807 | 0.5798 | 0.5650 |
| extra_trees | 0.9823 | 0.9447 | 0.7965 | 0.6066 | 0.7166 | 0.5649 |

## Karışıklık matrisleri (test)

| Model | TP | FP | TN | FN |
|---|---|---|---|---|
| lightgbm | 3,896 | 2,265 | 90,428 | 2,290 |
| xgboost | 3,724 | 1,969 | 90,724 | 2,462 |
| adaboost | 2,218 | 2,208 | 90,485 | 3,968 |
| karar_agaci | 3,604 | 2,967 | 89,726 | 2,582 |
| extra_trees | 3,813 | 3,500 | 89,193 | 2,373 |

Aynı matris veritabanından: `EXEC dbo.sp_ConfusionMatrix @ModelID = <id>;`

## Özellik önemi – lightgbm

Permütasyon önemi: özelliğin değerleri karıştırıldığında test PR-AUC'sindeki ortalama düşüş (30.000 kayıtlık örneklem, 3 tekrar).

| # | Özellik | PR-AUC düşüşü | Std |
|---|---|---|---|
| 1 | `Age` | 0.1851 | 0.0050 |
| 2 | `EducationLevel` | 0.1282 | 0.0016 |
| 3 | `WeeksWorkedInYear` | 0.1077 | 0.0017 |
| 4 | `CapitalGains` | 0.0679 | 0.0050 |
| 5 | `SexID` | 0.0635 | 0.0015 |
| 6 | `NumPersonsWorkedForEmp` | 0.0305 | 0.0017 |
| 7 | `DividendsFromStocks` | 0.0235 | 0.0008 |
| 8 | `OccupationCode` | 0.0224 | 0.0013 |
| 9 | `CapitalLosses` | 0.0216 | 0.0008 |
| 10 | `TaxFilerStatusID` | 0.0179 | 0.0011 |
| 11 | `IndustryCode` | 0.0136 | 0.0013 |
| 12 | `HouseholdSummaryID` | 0.0135 | 0.0003 |
| 13 | `HasInvestment` | 0.0111 | 0.0008 |
| 14 | `IsProfessionalOcc` | 0.0107 | 0.0006 |
| 15 | `MajorOccupationID` | 0.0071 | 0.0003 |

## Notlar

- Sınıflar dengesiz olduğu için accuracy tek başına anlamlı değildir: her kişiye "50K altı" diyen model bile test'te 93.74% accuracy alır. Karşılaştırma PR-AUC ve F1 ile yapılır.
- Karar eşiği test kümesine bakılmadan, train içinden ayrılan doğrulama parçasında seçildi.
- Sonuçlar veritabanında: `SELECT * FROM dbo.vw_ModelComparison ORDER BY DataSplit, pr_auc DESC;`
