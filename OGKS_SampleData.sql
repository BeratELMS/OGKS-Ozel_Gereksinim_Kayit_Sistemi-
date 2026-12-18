
USE OGKS_DB;
GO

-- Tablolar doluysa çalıştırmayı durdur (çift kayıt olmasın)
IF EXISTS (SELECT 1 FROM Roles) OR EXISTS (SELECT 1 FROM Users)
BEGIN
    RAISERROR(N'Veritabanında zaten veri var. Örnek veri sadece boş veritabanına yüklenir.', 16, 1);
    SET NOEXEC ON;
END
GO

DECLARE @today DATETIME = CAST(CAST(GETDATE() AS DATE) AS DATETIME); -- bugün 00:00


INSERT INTO Roles(RoleName) VALUES
(N'Admin'), (N'Veli'), (N'Uzman'), (N'Doktor');                       -- RoleID 1-4

INSERT INTO Disability_Types(TypeName, Category, Description) VALUES
(N'Otizm Spektrum Bozukluğu', N'Nörogelişimsel', N'Sosyal iletişim ve davranış alanında farklılıklar'),
(N'Spinal Müsküler Atrofi (SMA)', N'Nöromüsküler', N'Kas güçsüzlüğüne yol açan genetik hastalık'),
(N'Zihinsel Yetersizlik', N'Zihinsel', NULL),
(N'Fiziksel Yetersizlik', N'Fiziksel', NULL);                         -- DisabilityTypeID 1-4

INSERT INTO Incident_Types(DisabilityTypeID, TypeName, Description) VALUES
(1,    N'Meltdown (duyusal/duygusal kriz)', N'Duyusal veya duygusal aşırı yüklenme'),
(1,    N'Kendine zarar verme',              N'Kendine yönelik zarar verici davranış'),
(2,    N'Solunum sıkıntısı',                N'Nefes darlığı, SpO2 düşüşü'),
(2,    N'Aspirasyon',                       N'Yutma güçlüğüne bağlı kaçırma'),
(2,    N'Düşme / kırık',                    N'Düşme veya transfer sırasında yaralanma'),
(NULL, N'Nöbet',                            N'Epileptik nöbet'),
(3,    N'Öfke nöbeti',                      N'Yoğun öfke ve davranış kontrolü kaybı'),
(NULL, N'Diğer',                            NULL);                     -- TypeID 1-8

INSERT INTO Institution(Name, Type, City) VALUES
(N'Papatya Özel Eğitim ve Rehabilitasyon Merkezi', N'Özel Eğitim', N'Ankara'),
(N'Lale Çocuk Nöroloji Kliniği', N'Hastane', N'Ankara');              -- InstitutionID 1-2


INSERT INTO Users(InstitutionID, FullName, Email, PasswordHash, Phone) VALUES
(1,    N'Yönetici Hesabı', 'admin@test.com',  '$2b$11$.euvT6NlLWRSlRlQZWqhoOEMb5R4APVewwhtTEywU/WkT/UPNkDL2', NULL),
(NULL, N'Fatma Demir',     'veli@test.com',   '$2b$11$0s/dOcL0NsbVsA1TR171F.TEkI.kGQqaKCcr3pcXag4pnkgVzETjq', N'0500 000 00 01'),
(1,    N'Uzm. Ali Yılmaz', 'uzman@test.com',  '$2b$11$WMRUWuFdZyiBUiIJlQTTL.C2gv.FheELzzCPv.VTcYUADN6VcGvaO', N'0500 000 00 02'),
(2,    N'Dr. Selin Aksoy', 'doktor@test.com', '$2b$11$FzoM9WZHZ3MsNNcJr8CgVubSyBsh/XSVMqYEh5lmVUBDcbcVBRpUK', N'0500 000 00 03');
                                                                       -- UserID 1-4
INSERT INTO User_Roles(UserID, RoleID) VALUES (1,1), (2,2), (3,3), (4,4);


INSERT INTO Individuals(FullName, TCIdentityNumber, BirthDate, Gender, Address) VALUES
(N'Ayşe Demir',    '10000000001', '2016-03-12', N'Kız',   N'Çankaya, Ankara'),
(N'Mehmet Kaya',   '10000000002', '2019-07-02', N'Erkek', N'Yenimahalle, Ankara'),
(N'Zeynep Arslan', '10000000003', '2014-11-23', N'Kız',   N'Keçiören, Ankara'),
(N'Emre Çelik',    '10000000004', '2017-01-30', N'Erkek', N'Etimesgut, Ankara');   -- IndividualID 1-4

INSERT INTO Diagnosis_Profiles(IndividualID, DisabilityTypeID, ICDCode, DiagnosisName, SeverityLevel, DiagnosedDate) VALUES
(1, 1, 'F84.0', N'Otizm Spektrum Bozukluğu',     N'Orta',  '2019-05-20'),
(2, 2, 'G12.1', N'Spinal Müsküler Atrofi Tip 2', N'Ağır',  '2020-09-14'),
(3, 3, 'F79',   N'Zihinsel Yetersizlik',         N'Hafif', '2018-02-08'),
(4, 1, 'F84.0', N'Otizm Spektrum Bozukluğu',     N'Hafif', '2020-04-03');          -- DiagnosisID 1-4

INSERT INTO SMA_Clinical_Details(DiagnosisID, SMAType, SMN1Deletion, SMN2CopyCount, GeneticTestDate, Notes) VALUES
(2, 2, N'Homozigot delesyon', 3, '2020-09-01', N'Evrysdi ve Spinraza tedavisi alıyor');

-- Veli: Ayşe, Mehmet | Uzman: Ayşe, Zeynep, Emre | Doktor: Mehmet, Zeynep
INSERT INTO Care_Team(IndividualID, UserID, RelationType) VALUES
(1, 2, N'Veli'),   (2, 2, N'Veli'),
(1, 3, N'Uzman'),  (3, 3, N'Uzman'),  (4, 3, N'Uzman'),
(2, 4, N'Doktor'), (3, 4, N'Doktor');


INSERT INTO Incident_Logs(IndividualID, TypeID, LoggedByUserID, SeverityScore, Triggers, Description, IncidentDate) VALUES
(1, 1, 2, 6, N'Gürültü, Kalabalık', N'Market kasasında sıra beklerken başladı, yaklaşık 15 dakika sürdü. Sessiz bir köşeye alınıp kulaklık takılınca sakinleşti.',
    DATEADD(MINUTE, 17*60+40, DATEADD(DAY, -1, @today))),
(4, 2, 3, 7, N'Aktivite geçişi', N'Seans sonunda oyuncağı bırakması istenince başını masaya vurdu. Yumuşak yüzeye yönlendirildi, 5 dakikada sakinleşti. Aileye bilgi verildi.',
    DATEADD(MINUTE, 15*60+10, DATEADD(DAY, -2, @today))),
(4, 1, 3, 5, N'Yorgunluk', N'Günün son seansında ağlama ve yere yatma. Mola verildi, seans kısa tutuldu.',
    DATEADD(MINUTE, 16*60+30, DATEADD(DAY, -3, @today))),
(2, 3, 2, 6, N'Ağrı / hastalık', N'Gece SpO2 %91''e düştü. Öksürük destek cihazı ve BiPAP ile toparladı, sabah doktora bilgi verildi.',
    DATEADD(MINUTE, 2*60+15, DATEADD(DAY, -4, @today))),
(1, 1, 2, 4, N'Rutin değişikliği', N'Okul servisi farklı saatte gelince evden çıkmak istemedi, 10 dakika sürdü. Görsel program kartıyla anlatılınca bindi.',
    DATEADD(MINUTE, 7*60+50, DATEADD(DAY, -5, @today))),
(4, 1, 3, 3, N'Gürültü', N'Yan odadaki tadilat sesi sırasında huzursuzluk, kısa süreli kulak kapama ve bağırma.',
    DATEADD(MINUTE, 11*60, DATEADD(DAY, -6, @today))),
(1, 1, 2, 8, N'Kalabalık, Gürültü', N'Doğum günü partisinde başladı, 25 dakika sürdü. Arabaya alınınca sakinleşti. Kalabalık ortamlarda kalma süresi kısaltılacak.',
    DATEADD(MINUTE, 19*60+20, DATEADD(DAY, -12, @today))),
(2, 5, 2, 5, NULL, N'Tekerlekli sandalyeden transfer sırasında kaydı, kırık yok. Doktor kontrolünde sorun bulunmadı.',
    DATEADD(MINUTE, 10*60, DATEADD(DAY, -21, @today)));


INSERT INTO Appointments(IndividualID, SpecialistUserID, InstitutionID, StartTime, EndTime, Status, Notes) VALUES
(1, 3, 1, DATEADD(MINUTE, 10*60,    @today),                   DATEADD(MINUTE, 10*60+45, @today),                   'Planned',   N'Duyusal entegrasyon seansı'),
(2, 4, 2, DATEADD(MINUTE, 14*60,    @today),                   DATEADD(MINUTE, 14*60+30, @today),                   'Planned',   N'Spinraza sonrası kontrol'),
(4, 3, 1, DATEADD(MINUTE, 16*60,    @today),                   DATEADD(MINUTE, 16*60+45, @today),                   'Planned',   NULL),
(4, 3, 1, DATEADD(MINUTE, 11*60,    DATEADD(DAY, 1, @today)),  DATEADD(MINUTE, 11*60+45, DATEADD(DAY, 1, @today)),  'Planned',   NULL),
(3, 4, 2, DATEADD(MINUTE, 9*60+30,  DATEADD(DAY, 3, @today)),  DATEADD(MINUTE, 10*60+15, DATEADD(DAY, 3, @today)),  'Planned',   N'Rutin kontrol'),
(4, 3, 1, DATEADD(MINUTE, 15*60,    DATEADD(DAY, -1, @today)), DATEADD(MINUTE, 15*60+45, DATEADD(DAY, -1, @today)), 'Completed', NULL),
(2, 4, 2, DATEADD(MINUTE, 13*60,    DATEADD(DAY, 2, @today)),  DATEADD(MINUTE, 13*60+30, DATEADD(DAY, 2, @today)),  'Cancelled', NULL);
                                                                       -- AppointmentID 1-7
INSERT INTO Sessions(AppointmentID, Summary, Attendance) VALUES
(6, N'Sıra bekleme ve aktivite geçişi çalışıldı. Görsel zamanlayıcı ile geçişler daha sakin oldu.', 'Attended');


INSERT INTO Medications(IndividualID, PrescribedByUserID, MedicationName, Dose, Frequency, Route, StartDate) VALUES
(1, 4, N'Risperidon',            N'Reçeteye göre',        N'Günde 1, akşam',          N'Oral',       DATEADD(MONTH, -6, @today)),
(2, 4, N'Evrysdi (risdiplam)',   N'Reçeteye göre',        N'Günde 1, yemekten sonra', N'Oral',       DATEADD(MONTH, -14, @today)),
(2, 4, N'D vitamini',            N'Reçeteye göre',        N'Günde 1',                 N'Oral',       DATEADD(MONTH, -3, @today)),
(2, 4, N'Spinraza (nusinersen)', N'Hastanede uygulanır',  N'4 ayda bir',              N'İntratekal', DATEADD(MONTH, -20, @today)),
(3, 4, N'Metilfenidat',          N'Reçeteye göre',        N'Günde 1, sabah',          N'Oral',       DATEADD(MONTH, -2, @today));
                                                                       -- MedicationID 1-5
INSERT INTO Medication_Logs(MedicationID, GivenByUserID, GivenAt, Status, Note) VALUES
(1, 2, DATEADD(MINUTE, 20*60, DATEADD(DAY, -1, @today)), 'Given',   NULL),
(2, 2, DATEADD(MINUTE, 13*60, DATEADD(DAY, -1, @today)), 'Given',   NULL),
(2, 2, DATEADD(MINUTE, 13*60, DATEADD(DAY, -2, @today)), 'Refused', N'Kustu, doz tekrarlanmadı, doktora soruldu'),
(5, 2, DATEADD(MINUTE, 8*60,  DATEADD(DAY, -1, @today)), 'Missed',  N'Sabah unutuldu');

INSERT INTO Side_Effect_Reports(MedicationID, ReportedByUserID, Description, Severity, ReportedAt, DoctorUserID, DoctorFeedback, FeedbackAt) VALUES
(2, 2, N'Son iki gündür ilacı aldıktan sonra hafif ishal oldu, iştahı biraz azaldı.', 2,
    DATEADD(MINUTE, 9*60+40, DATEADD(DAY, -3, @today)), 4,
    N'Risdiplamda görülebilen bir yan etki. Bol sıvı verin, 3 günden uzun sürerse veya ateş eklenirse kontrole gelin.',
    DATEADD(MINUTE, 14*60+5, DATEADD(DAY, -2, @today))),
(1, 2, N'Akşam dozundan sonra sabah çok uykulu kalkıyor, okulda uyuklama şikâyeti geldi.', 3,
    DATEADD(MINUTE, 20*60+15, DATEADD(DAY, -1, @today)), NULL, NULL, NULL),
(5, 3, N'Seanslarda öğleden sonra belirgin huzursuzluk ve iştahsızlık gözlemlendi.', 2,
    DATEADD(MINUTE, 11*60+30, @today), NULL, NULL, NULL);

PRINT N'Örnek veri yüklendi.';
GO



-- 1) Bireylere göre son 30 günün kriz sayısı ve ortalama şiddeti
SELECT i.FullName AS Birey,
       COUNT(l.IncidentID) AS KrizSayisi,
       CAST(AVG(CAST(l.SeverityScore AS DECIMAL(4,1))) AS DECIMAL(4,1)) AS OrtalamaSiddet
FROM Individuals i
LEFT JOIN Incident_Logs l
       ON l.IndividualID = i.IndividualID
      AND l.IncidentDate >= DATEADD(DAY, -30, GETDATE())
GROUP BY i.FullName
ORDER BY KrizSayisi DESC;

-- 2) En sık görülen tetikleyiciler (SQL Server 2017 ve üzeri)
SELECT TRIM(t.value) AS Tetikleyici, COUNT(*) AS Adet
FROM Incident_Logs l
CROSS APPLY STRING_SPLIT(l.Triggers, ',') t
WHERE l.Triggers IS NOT NULL
GROUP BY TRIM(t.value)
ORDER BY Adet DESC;

-- 3) Bugünkü randevular
SELECT FORMAT(a.StartTime, 'HH:mm') AS Saat, i.FullName AS Birey, u.FullName AS Uzman, a.Status AS Durum
FROM Appointments a
JOIN Individuals i ON i.IndividualID = a.IndividualID
JOIN Users u       ON u.UserID = a.SpecialistUserID
WHERE CAST(a.StartTime AS DATE) = CAST(GETDATE() AS DATE)
ORDER BY a.StartTime;

-- 4) Doktor yanıtı bekleyen yan etki bildirimleri
SELECT i.FullName AS Birey, m.MedicationName AS Ilac, s.Severity AS Siddet,
       u.FullName AS Bildiren, s.ReportedAt AS Tarih
FROM Side_Effect_Reports s
JOIN Medications m ON m.MedicationID = s.MedicationID
JOIN Individuals i ON i.IndividualID = m.IndividualID
JOIN Users u       ON u.UserID = s.ReportedByUserID
WHERE s.DoctorFeedback IS NULL
ORDER BY s.ReportedAt;
GO

SET NOEXEC OFF;
GO
