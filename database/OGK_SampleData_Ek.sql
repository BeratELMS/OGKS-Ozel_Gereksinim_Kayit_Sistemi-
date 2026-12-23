
USE OGKS_DB;
GO

IF NOT EXISTS (SELECT 1 FROM Individuals) OR EXISTS (SELECT 1 FROM Equipment) OR EXISTS (SELECT 1 FROM Respiratory_Logs)
BEGIN
    RAISERROR(N'Önce OGKS_SampleData.sql çalıştırılmalı ve cihaz/solunum tabloları boş olmalı.', 16, 1);
    SET NOEXEC ON;
END
GO

DECLARE @today DATETIME = CAST(CAST(GETDATE() AS DATE) AS DATETIME);


INSERT INTO Users(InstitutionID, FullName, Email, PasswordHash, Phone, IsActive) VALUES
(1, N'Fzt. Can Öztürk', 'can@test.com', '$2b$11$J/6JWrYBh2DNKjbDu.E/1O0AiItGxcJN3svOeZHLI1i7nMszRXIAa', N'0500 000 00 04', 1),
(NULL, N'Hasan Kaya', 'hasan@test.com', '$2b$11$vBk9HATY8qQM8jqFG84UNOOqEkZvLCHHMKaHOlo7yD6qYFSE5B/z2', N'0500 000 00 05', 1),
(NULL, N'Elif Çelik', 'elif@test.com', '$2b$11$3rbUA0w9n/MfRXOlsql7l.SJ4Ey61Hs86gdOK8IMfeVwp/auU2jFS', N'0500 000 00 06', 1),
(1, N'Uzm. Deniz Ak', 'deniz@test.com', '$2b$11$FqtHD5aDTAxcH8pO3ds0uOswasR05zwTfyrSOPG.wzkOnrm/zwx3O', NULL, 0);

INSERT INTO User_Roles(UserID, RoleID) VALUES (5,3), (6,2), (7,2), (8,3);

-- Fizyoterapist ve baba Mehmet'in, anne Emre'nin bakım ekibinde. Deniz Ak pasif kullanıcı.
INSERT INTO Care_Team(IndividualID, UserID, RelationType) VALUES
(2, 5, N'Uzman'), (2, 6, N'Veli'), (4, 7, N'Veli');


INSERT INTO Respiratory_Logs(IndividualID, LoggedByUserID, SpO2, FVC, NIVHours, CoughAssistUsed, Notes, LogDate) VALUES
(2, 2, 97, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -29, @today))),
(2, 2, 96, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -27, @today))),
(2, 2, 97, NULL, 8.5, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -25, @today))),
(2, 2, 96, NULL, 9, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -23, @today))),
(2, 2, 97, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -21, @today))),
(2, 2, 96, NULL, 9.5, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -19, @today))),
(2, 2, 97, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -17, @today))),
(2, 2, 95, NULL, 10, 1, N'Hafif burun akıntısı başladı.', DATEADD(MINUTE, 480, DATEADD(DAY, -15, @today))),
(2, 2, 95, NULL, 10, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -13, @today))),
(2, 2, 96, NULL, 9.5, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -11, @today))),
(2, 2, 96, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -9, @today))),
(2, 2, 95, NULL, 10, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -7, @today))),
(2, 2, 94, NULL, 11, 1, N'Öksürük arttı, balgam koyu.', DATEADD(MINUTE, 480, DATEADD(DAY, -5, @today))),
(2, 2, 91, NULL, 12, 1, N'Gece düşüş: BiPAP ve öksürük cihazıyla 94''e çıktı, doktora bilgi verildi.', DATEADD(MINUTE, 120, DATEADD(DAY, -4, @today))),
(2, 2, 94, NULL, 11, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -3, @today))),
(2, 2, 95, NULL, 10, 1, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -2, @today))),
(2, 2, 96, NULL, 9.5, 0, NULL, DATEADD(MINUTE, 480, DATEADD(DAY, -1, @today))),
(2, 2, 96, NULL, 9, 0, NULL, DATEADD(MINUTE, 480, @today));


INSERT INTO Functional_Assessments(IndividualID, AssessedByUserID, ScaleName, Score, AssessmentDate, Notes) VALUES
(2, 4, 'HFMSE', 18, DATEADD(DAY, -540, @today), NULL),
(2, 4, 'HFMSE', 20, DATEADD(DAY, -420, @today), NULL),
(2, 4, 'HFMSE', 21, DATEADD(DAY, -300, @today), NULL),
(2, 4, 'HFMSE', 23, DATEADD(DAY, -180, @today), NULL),
(2, 4, 'HFMSE', 24, DATEADD(DAY, -60, @today), N'Oturma dengesi belirgin iyileşti.'),
(2, 4, 'RULM', 15, DATEADD(DAY, -420, @today), NULL),
(2, 4, 'RULM', 17, DATEADD(DAY, -180, @today), NULL),
(2, 4, 'RULM', 18, DATEADD(DAY, -60, @today), NULL);


INSERT INTO Treatment_Schedules(IndividualID, MedicationID, AppointmentID, TreatmentName, Route, DoseDate, NextDoseDate, Status, Notes) VALUES
(2, 4, NULL, N'Spinraza (nusinersen)', N'İntratekal', DATEADD(DAY, -230, @today), DATEADD(DAY, -110, @today), 'Done',    NULL),
(2, 4, NULL, N'Spinraza (nusinersen)', N'İntratekal', DATEADD(DAY, -110, @today), DATEADD(DAY, 10, @today),   'Done',    NULL),
(2, 4, NULL, N'Spinraza (nusinersen)', N'İntratekal', DATEADD(DAY, 10, @today),   NULL,         'Planned', N'Hastane randevusu alınacak');


INSERT INTO Growth_Records(IndividualID, MeasuredByUserID, WeightKg, HeightCm, MeasuredDate) VALUES
(2, 4, 19.5, 112.0, DATEADD(DAY, -365, @today)),
(2, 4, 20.8, 116.0, DATEADD(DAY, -180, @today)),
(2, 4, 21.6, 119.0, DATEADD(DAY, -30, @today));


INSERT INTO Equipment(InstitutionID, Name, Type, SerialNo, Status, MaintenanceDate) VALUES
(1, N'Çocuk tekerlekli sandalyesi', N'Tekerlekli sandalye', 'TS-1001', 'Assigned', DATEADD(DAY, 20, @today)),
(2, N'Öksürük destek cihazı', N'Solunum cihazı', 'OD-2001', 'Assigned', DATEADD(DAY, -3, @today)),
(2, N'BiPAP cihazı', N'Solunum cihazı', 'BP-3001', 'Assigned', DATEADD(DAY, 60, @today)),
(1, N'Ağırlıklı yelek', N'Duyusal materyal', 'AY-4001', 'Assigned', NULL),
(1, N'Görsel program panosu', N'Eğitim materyali', 'GP-5001', 'Assigned', NULL),
(1, N'Ayak bileği ortezi (çift)', N'Ortez', 'OR-6001', 'Available', DATEADD(DAY, 90, @today)),
(1, N'Duyusal oyun seti', N'Duyusal materyal', 'DS-7001', 'Maintenance', DATEADD(DAY, -1, @today)),
(1, N'Ayakta durma sehpası', N'Fizyoterapi', 'AS-8001', 'Available', DATEADD(DAY, 5, @today));

-- ReturnDate NULL olan kayıt = cihaz hâlâ o bireyde (aynı anda tek aktif zimmet, unique index ile korunur)
INSERT INTO Equipment_Assignments(EquipmentID, IndividualID, AssignedByUserID, AssignedDate, ReturnDate, Note) VALUES
(1, 2, 1, DATEADD(DAY, -200, @today), NULL, NULL),
(2, 2, 1, DATEADD(DAY, -150, @today), NULL, N'Evde kullanım için'),
(3, 2, 1, DATEADD(DAY, -300, @today), NULL, N'Gece kullanımı'),
(4, 1, 3, DATEADD(DAY, -40, @today), NULL, NULL),
(5, 4, 3, DATEADD(DAY, -30, @today), NULL, NULL),
(6, 3, 1, DATEADD(DAY, -120, @today), DATEADD(DAY, -60, @today), N'Ölçü küçüldü, iade edildi');

PRINT N'Ek örnek veri yüklendi.';
GO

-- Kontrol: Mehmet'in son 7 gündeki SpO2 ortalaması ve en düşük değeri
SELECT i.FullName AS Birey,
       CAST(AVG(CAST(r.SpO2 AS DECIMAL(5,1))) AS DECIMAL(5,1)) AS OrtalamaSpO2,
       MIN(r.SpO2) AS EnDusukSpO2,
       SUM(CASE WHEN r.SpO2 < 94 THEN 1 ELSE 0 END) AS AltSinirAltinda
FROM Respiratory_Logs r
JOIN Individuals i ON i.IndividualID = r.IndividualID
WHERE r.LogDate >= DATEADD(DAY, -7, GETDATE())
GROUP BY i.FullName;
GO

SET NOEXEC OFF;
GO
