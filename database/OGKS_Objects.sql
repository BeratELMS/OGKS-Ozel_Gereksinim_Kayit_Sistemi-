
USE OGKS_DB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO



-- Doğum tarihinden bugünkü yaşı hesaplar
CREATE OR ALTER FUNCTION dbo.fn_Yas (@BirthDate DATE)
RETURNS INT
AS
BEGIN
    IF @BirthDate IS NULL RETURN NULL;
    DECLARE @bugun DATE = CAST(GETDATE() AS DATE);
    DECLARE @yas INT = DATEDIFF(YEAR, @BirthDate, @bugun);
    IF DATEADD(YEAR, @yas, @BirthDate) > @bugun SET @yas = @yas - 1;
    RETURN @yas;
END
GO

-- Kullanıcı bu bireyin verisine erişebilir mi? (RBAC: yönetici her bireye, diğerleri bakım ekibindeki bireylere)
CREATE OR ALTER FUNCTION dbo.fn_YetkiliMi (@UserID INT, @IndividualID INT)
RETURNS BIT
AS
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Users WHERE UserID = @UserID AND IsActive = 1)
        RETURN 0;
    IF EXISTS (SELECT 1 FROM dbo.User_Roles ur
               JOIN dbo.Roles r ON r.RoleID = ur.RoleID
               WHERE ur.UserID = @UserID AND r.RoleName = N'Admin')
        RETURN 1;
    IF EXISTS (SELECT 1 FROM dbo.Care_Team
               WHERE UserID = @UserID AND IndividualID = @IndividualID)
        RETURN 1;
    RETURN 0;
END
GO

-- Kullanıcının belirtilen rolü var mı?
CREATE OR ALTER FUNCTION dbo.fn_RolVarMi (@UserID INT, @RoleName NVARCHAR(50))
RETURNS BIT
AS
BEGIN
    IF EXISTS (SELECT 1 FROM dbo.User_Roles ur
               JOIN dbo.Roles r ON r.RoleID = ur.RoleID
               JOIN dbo.Users u ON u.UserID = ur.UserID
               WHERE ur.UserID = @UserID AND r.RoleName = @RoleName AND u.IsActive = 1)
        RETURN 1;
    RETURN 0;
END
GO



-- Bireylerin tek satırlık özeti (panel ekranının veritabanı karşılığı)
CREATE OR ALTER VIEW dbo.vw_BireyOzet
AS
SELECT
    i.IndividualID,
    i.FullName,
    dbo.fn_Yas(i.BirthDate) AS Yas,
    i.Gender,
    (SELECT STRING_AGG(d.DiagnosisName + N' (' + d.ICDCode + N')', N', ')
       FROM dbo.Diagnosis_Profiles d WHERE d.IndividualID = i.IndividualID)                   AS Tanilar,
    (SELECT COUNT(*) FROM dbo.Medications m
       WHERE m.IndividualID = i.IndividualID AND m.IsActive = 1)                                AS AktifIlac,
    (SELECT COUNT(*) FROM dbo.Incident_Logs l
       WHERE l.IndividualID = i.IndividualID AND l.IncidentDate >= DATEADD(DAY, -30, GETDATE())) AS Kriz30Gun,
    (SELECT MIN(a.StartTime) FROM dbo.Appointments a
       WHERE a.IndividualID = i.IndividualID AND a.Status = 'Planned' AND a.StartTime >= GETDATE()) AS SiradakiRandevu,
    (SELECT COUNT(*) FROM dbo.BEP_Goals g
       WHERE g.IndividualID = i.IndividualID AND g.Status = 'Active')                         AS AktifBEPHedefi,
    (SELECT COUNT(*) FROM dbo.Equipment_Assignments ea
       WHERE ea.IndividualID = i.IndividualID AND ea.ReturnDate IS NULL)                      AS ZimmetliCihaz
FROM dbo.Individuals i
WHERE i.IsActive = 1;
GO

-- Yaklaşan (planlanmış) randevular
CREATE OR ALTER VIEW dbo.vw_YaklasanRandevular
AS
SELECT
    a.AppointmentID,
    a.StartTime,
    a.EndTime,
    DATEDIFF(MINUTE, a.StartTime, a.EndTime) AS SureDakika,
    i.IndividualID,
    i.FullName  AS Birey,
    u.UserID    AS UzmanID,
    u.FullName  AS Uzman,
    ins.Name    AS Kurum,
    a.Notes
FROM dbo.Appointments a
JOIN dbo.Individuals i   ON i.IndividualID = a.IndividualID
JOIN dbo.Users u         ON u.UserID = a.SpecialistUserID
LEFT JOIN dbo.Institution ins ON ins.InstitutionID = a.InstitutionID
WHERE a.Status = 'Planned' AND a.StartTime >= CAST(GETDATE() AS DATE);
GO

-- Doktor yanıtı bekleyen yan etki bildirimleri
CREATE OR ALTER VIEW dbo.vw_BekleyenYanEtkiler
AS
SELECT
    s.ReportID,
    i.IndividualID,
    i.FullName        AS Birey,
    m.MedicationName  AS Ilac,
    s.Severity        AS Siddet,
    s.Description     AS Aciklama,
    u.FullName        AS Bildiren,
    s.ReportedAt,
    DATEDIFF(HOUR, s.ReportedAt, GETDATE()) AS BeklemeSaati
FROM dbo.Side_Effect_Reports s
JOIN dbo.Medications m ON m.MedicationID = s.MedicationID
JOIN dbo.Individuals i ON i.IndividualID = m.IndividualID
JOIN dbo.Users u       ON u.UserID = s.ReportedByUserID
WHERE s.DoctorFeedback IS NULL;
GO

-- Cihazların güncel durumu, kimde olduğu ve bakım durumu
CREATE OR ALTER VIEW dbo.vw_CihazDurum
AS
SELECT
    e.EquipmentID,
    e.Name,
    e.Type,
    e.SerialNo,
    e.Status,
    i.FullName       AS Kimde,
    ea.AssignedDate  AS ZimmetTarihi,
    e.MaintenanceDate,
    CASE
        WHEN e.MaintenanceDate IS NULL                                    THEN N'Bakım gerekmiyor'
        WHEN e.MaintenanceDate < CAST(GETDATE() AS DATE)                  THEN N'Gecikti'
        WHEN e.MaintenanceDate <= DATEADD(DAY, 14, CAST(GETDATE() AS DATE)) THEN N'Yaklaşıyor'
        ELSE N'Zamanı var'
    END AS BakimDurumu
FROM dbo.Equipment e
LEFT JOIN dbo.Equipment_Assignments ea ON ea.EquipmentID = e.EquipmentID AND ea.ReturnDate IS NULL
LEFT JOIN dbo.Individuals i            ON i.IndividualID = ea.IndividualID;
GO

-- BEP hedeflerinin ilk/son puanı ve ilerlemesi (pencere fonksiyonları)
CREATE OR ALTER VIEW dbo.vw_BEPIlerleme
AS
WITH puan AS (
    SELECT s.GoalID, s.Score,
           ROW_NUMBER() OVER (PARTITION BY s.GoalID ORDER BY s.ScoreDate, s.ScoreID)            AS ilk,
           ROW_NUMBER() OVER (PARTITION BY s.GoalID ORDER BY s.ScoreDate DESC, s.ScoreID DESC) AS son,
           COUNT(*)     OVER (PARTITION BY s.GoalID)                                           AS seans
    FROM dbo.BEP_Scores s
)
SELECT
    g.GoalID,
    g.IndividualID,
    i.FullName AS Birey,
    g.Title    AS Hedef,
    g.Status   AS Durum,
    g.TargetDate,
    MAX(CASE WHEN p.ilk = 1 THEN p.Score END) AS IlkPuan,
    MAX(CASE WHEN p.son = 1 THEN p.Score END) AS SonPuan,
    MAX(CASE WHEN p.son = 1 THEN p.Score END) - MAX(CASE WHEN p.ilk = 1 THEN p.Score END) AS Ilerleme,
    ISNULL(MAX(p.seans), 0) AS SeansSayisi
FROM dbo.BEP_Goals g
JOIN dbo.Individuals i ON i.IndividualID = g.IndividualID
LEFT JOIN puan p       ON p.GoalID = g.GoalID
GROUP BY g.GoalID, g.IndividualID, i.FullName, g.Title, g.Status, g.TargetDate;
GO

-- Son 7 günde %94'ün altına düşen SpO2 ölçümleri (SMA takibi)
CREATE OR ALTER VIEW dbo.vw_DusukSpO2
AS
SELECT
    r.RespLogID,
    i.IndividualID,
    i.FullName AS Birey,
    r.SpO2,
    r.NIVHours,
    r.CoughAssistUsed,
    r.Notes,
    r.LogDate,
    u.FullName AS Kaydeden
FROM dbo.Respiratory_Logs r
JOIN dbo.Individuals i ON i.IndividualID = r.IndividualID
JOIN dbo.Users u       ON u.UserID = r.LoggedByUserID
WHERE r.SpO2 < 94 AND r.LogDate >= DATEADD(DAY, -7, GETDATE());
GO



-- Randevu çakışması: aynı uzmanın veya aynı bireyin kesişen saatte ikinci aktif randevusu olamaz.
-- (Tablodaki unique index sadece aynı başlangıç saatini yakalar; bu trigger kısmi örtüşmeleri de yakalar.)
CREATE OR ALTER TRIGGER dbo.trg_Appointments_CakismaKontrol
ON dbo.Appointments
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted n
        JOIN dbo.Appointments a
          ON a.AppointmentID <> n.AppointmentID
         AND a.Status <> 'Cancelled'
         AND n.Status <> 'Cancelled'
         AND a.StartTime < n.EndTime
         AND a.EndTime   > n.StartTime
         AND (a.SpecialistUserID = n.SpecialistUserID OR a.IndividualID = n.IndividualID)
    )
    BEGIN
        -- trigger içindeki hata tüm işlemi (transaction) otomatik geri alır
        ;THROW 50100, N'Randevu çakışması: aynı uzmanın veya aynı bireyin bu saat aralığında başka bir randevusu var.', 1;
    END
END
GO

-- Zimmet kaydı eklenince/iade edilince cihaz durumunu otomatik günceller.
-- Bakımdaki veya kullanım dışı cihaz zimmetlenemez.
CREATE OR ALTER TRIGGER dbo.trg_EquipmentAssignments_Durum
ON dbo.Equipment_Assignments
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted n
        JOIN dbo.Equipment e ON e.EquipmentID = n.EquipmentID
        WHERE n.ReturnDate IS NULL AND e.Status IN ('Maintenance', 'Retired')
    )
    BEGIN
        -- trigger içindeki hata tüm işlemi (transaction) otomatik geri alır
        ;THROW 50110, N'Bakımda veya kullanım dışı olan cihaz zimmetlenemez.', 1;
    END

    -- yeni aktif zimmet -> Assigned
    UPDATE e SET e.Status = 'Assigned'
    FROM dbo.Equipment e
    JOIN inserted n ON n.EquipmentID = e.EquipmentID
    WHERE n.ReturnDate IS NULL;

    -- iade edildi ve başka aktif zimmet yok -> Available
    UPDATE e SET e.Status = 'Available'
    FROM dbo.Equipment e
    JOIN inserted n ON n.EquipmentID = e.EquipmentID
    WHERE n.ReturnDate IS NOT NULL
      AND e.Status = 'Assigned'
      AND NOT EXISTS (SELECT 1 FROM dbo.Equipment_Assignments x
                      WHERE x.EquipmentID = e.EquipmentID AND x.ReturnDate IS NULL);
END
GO

-- BEP iş kuralı: son 3 seans puanının üçü de 80 ve üzeriyse aktif hedef otomatik "Achieved" olur.
CREATE OR ALTER TRIGGER dbo.trg_BEPScores_OlcutKontrol
ON dbo.BEP_Scores
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE g SET g.Status = 'Achieved'
    FROM dbo.BEP_Goals g
    WHERE g.Status = 'Active'
      AND g.GoalID IN (SELECT GoalID FROM inserted)
      AND (SELECT COUNT(*)
           FROM (SELECT TOP 3 s.Score
                 FROM dbo.BEP_Scores s
                 WHERE s.GoalID = g.GoalID
                 ORDER BY s.ScoreDate DESC, s.ScoreID DESC) son3
           WHERE son3.Score >= 80) = 3;
END
GO



-- Randevu oluştur: süre, çalışma saati, geçmiş tarih, rol ve çakışma kontrolü
CREATE OR ALTER PROCEDURE dbo.sp_RandevuOlustur
    @IndividualID     INT,
    @SpecialistUserID INT,
    @StartTime        DATETIME,
    @SureDakika       INT = 45,
    @InstitutionID    INT = NULL,
    @Notes            NVARCHAR(255) = NULL,
    @YeniRandevuID    INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @EndTime DATETIME = DATEADD(MINUTE, @SureDakika, @StartTime);
    DECLARE @msg NVARCHAR(400);

    IF @SureDakika NOT BETWEEN 15 AND 240
    BEGIN
        ;THROW 50001, N'Randevu süresi 15 ile 240 dakika arasında olmalı.', 1;
    END
    IF @StartTime < GETDATE()
    BEGIN
        ;THROW 50002, N'Geçmiş bir saate randevu verilemez.', 1;
    END
    IF CAST(@StartTime AS TIME) < '08:00' OR CAST(@EndTime AS TIME) > '18:00'
       OR CAST(@StartTime AS DATE) <> CAST(@EndTime AS DATE)
    BEGIN
        ;THROW 50003, N'Randevu 08:00-18:00 çalışma saatleri içinde olmalı.', 1;
    END
    IF dbo.fn_RolVarMi(@SpecialistUserID, N'Uzman') = 0 AND dbo.fn_RolVarMi(@SpecialistUserID, N'Doktor') = 0
    BEGIN
        ;THROW 50004, N'Seçilen kullanıcı aktif bir uzman veya doktor değil.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.Individuals WHERE IndividualID = @IndividualID AND IsActive = 1)
    BEGIN
        ;THROW 50005, N'Birey bulunamadı veya pasif.', 1;
    END

    SELECT TOP 1 @msg = N'Uzmanın ' + FORMAT(StartTime, 'dd.MM.yyyy HH:mm') + N'-' + FORMAT(EndTime, 'HH:mm') + N' arası dolu.'
    FROM dbo.Appointments
    WHERE SpecialistUserID = @SpecialistUserID AND Status <> 'Cancelled'
      AND StartTime < @EndTime AND EndTime > @StartTime;
    IF @msg IS NOT NULL
    BEGIN
        ;THROW 50006, @msg, 1;
    END

    SELECT TOP 1 @msg = N'Bireyin ' + FORMAT(StartTime, 'dd.MM.yyyy HH:mm') + N'-' + FORMAT(EndTime, 'HH:mm') + N' arasında başka randevusu var.'
    FROM dbo.Appointments
    WHERE IndividualID = @IndividualID AND Status <> 'Cancelled'
      AND StartTime < @EndTime AND EndTime > @StartTime;
    IF @msg IS NOT NULL
    BEGIN
        ;THROW 50007, @msg, 1;
    END

    INSERT INTO dbo.Appointments(IndividualID, SpecialistUserID, InstitutionID, StartTime, EndTime, Status, Notes)
    VALUES (@IndividualID, @SpecialistUserID, @InstitutionID, @StartTime, @EndTime, 'Planned', @Notes);

    SET @YeniRandevuID = SCOPE_IDENTITY();
END
GO

-- Randevu durumunu değiştir. "Completed" olunca seans kaydı da açılır (tek transaction).
CREATE OR ALTER PROCEDURE dbo.sp_RandevuDurumGuncelle
    @AppointmentID INT,
    @YeniDurum     NVARCHAR(20),
    @SeansOzeti    NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @eski NVARCHAR(20);
    SELECT @eski = Status FROM dbo.Appointments WHERE AppointmentID = @AppointmentID;

    IF @eski IS NULL
    BEGIN
        ;THROW 50010, N'Randevu bulunamadı.', 1;
    END
    IF @eski <> 'Planned'
    BEGIN
        ;THROW 50011, N'Sadece planlanmış randevunun durumu değiştirilebilir.', 1;
    END
    IF @YeniDurum NOT IN ('Completed', 'Cancelled', 'NoShow')
    BEGIN
        ;THROW 50012, N'Geçersiz durum. Completed, Cancelled veya NoShow olmalı.', 1;
    END

    BEGIN TRANSACTION;
        UPDATE dbo.Appointments SET Status = @YeniDurum WHERE AppointmentID = @AppointmentID;
        IF @YeniDurum = 'Completed'
            INSERT INTO dbo.Sessions(AppointmentID, Summary, Attendance)
            VALUES (@AppointmentID, @SeansOzeti, 'Attended');
    COMMIT TRANSACTION;
END
GO

-- Kriz kaydı: yetki, kriz tipinin bireyin tanısına uygunluğu, şiddet ve tarih kontrolü
CREATE OR ALTER PROCEDURE dbo.sp_KrizKaydet
    @IndividualID   INT,
    @TypeID         INT,
    @LoggedByUserID INT,
    @SeverityScore  INT,
    @Triggers       NVARCHAR(255) = NULL,
    @Description    NVARCHAR(MAX) = NULL,
    @IncidentDate   DATETIME = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @IncidentDate = ISNULL(@IncidentDate, GETDATE());

    IF dbo.fn_YetkiliMi(@LoggedByUserID, @IndividualID) = 0
    BEGIN
        ;THROW 50020, N'Bu birey için kayıt girme yetkiniz yok.', 1;
    END
    IF @SeverityScore NOT BETWEEN 1 AND 10
    BEGIN
        ;THROW 50021, N'Şiddet 1 ile 10 arasında olmalı.', 1;
    END
    IF @IncidentDate > DATEADD(MINUTE, 1, GETDATE())
    BEGIN
        ;THROW 50022, N'Gelecekteki bir zamana kriz kaydı girilemez.', 1;
    END
    IF NOT EXISTS (
        SELECT 1 FROM dbo.Incident_Types t
        WHERE t.TypeID = @TypeID
          AND (t.DisabilityTypeID IS NULL
               OR t.DisabilityTypeID IN (SELECT d.DisabilityTypeID FROM dbo.Diagnosis_Profiles d WHERE d.IndividualID = @IndividualID))
    )
    BEGIN
        ;THROW 50023, N'Bu kriz tipi bireyin tanısıyla uyumlu değil.', 1;
    END

    INSERT INTO dbo.Incident_Logs(IndividualID, TypeID, LoggedByUserID, SeverityScore, Triggers, Description, IncidentDate)
    VALUES (@IndividualID, @TypeID, @LoggedByUserID, @SeverityScore, NULLIF(LTRIM(RTRIM(@Triggers)), N''), @Description, @IncidentDate);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS YeniKrizID;
END
GO

-- Bakıcı/veli yan etki bildirir
CREATE OR ALTER PROCEDURE dbo.sp_YanEtkiBildir
    @MedicationID     INT,
    @ReportedByUserID INT,
    @Severity         INT,
    @Description      NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IndividualID INT;
    SELECT @IndividualID = IndividualID FROM dbo.Medications WHERE MedicationID = @MedicationID AND IsActive = 1;

    IF @IndividualID IS NULL
    BEGIN
        ;THROW 50030, N'Aktif ilaç bulunamadı.', 1;
    END
    IF dbo.fn_YetkiliMi(@ReportedByUserID, @IndividualID) = 0
    BEGIN
        ;THROW 50031, N'Bu bireyin ilacı için bildirim yapma yetkiniz yok.', 1;
    END
    IF @Severity NOT BETWEEN 1 AND 5
    BEGIN
        ;THROW 50032, N'Şiddet 1 ile 5 arasında olmalı.', 1;
    END
    IF LEN(LTRIM(RTRIM(ISNULL(@Description, N'')))) < 10
    BEGIN
        ;THROW 50033, N'Açıklama en az 10 karakter olmalı.', 1;
    END

    INSERT INTO dbo.Side_Effect_Reports(MedicationID, ReportedByUserID, Description, Severity)
    VALUES (@MedicationID, @ReportedByUserID, @Description, @Severity);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS YeniBildirimID;
END
GO

-- Doktor yan etki bildirimini yanıtlar (sadece doktor rolü, sadece bir kez)
CREATE OR ALTER PROCEDURE dbo.sp_YanEtkiYanitla
    @ReportID     INT,
    @DoctorUserID INT,
    @Feedback     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IndividualID INT, @mevcut NVARCHAR(MAX);
    SELECT @IndividualID = m.IndividualID, @mevcut = s.DoctorFeedback
    FROM dbo.Side_Effect_Reports s
    JOIN dbo.Medications m ON m.MedicationID = s.MedicationID
    WHERE s.ReportID = @ReportID;

    IF @IndividualID IS NULL
    BEGIN
        ;THROW 50040, N'Bildirim bulunamadı.', 1;
    END
    IF dbo.fn_RolVarMi(@DoctorUserID, N'Doktor') = 0
    BEGIN
        ;THROW 50041, N'Bildirimleri yalnızca doktor yanıtlayabilir.', 1;
    END
    IF dbo.fn_YetkiliMi(@DoctorUserID, @IndividualID) = 0
    BEGIN
        ;THROW 50042, N'Bu birey sizin bakım ekibinizde değil.', 1;
    END
    IF @mevcut IS NOT NULL
    BEGIN
        ;THROW 50043, N'Bu bildirim zaten yanıtlanmış.', 1;
    END

    UPDATE dbo.Side_Effect_Reports
    SET DoctorUserID = @DoctorUserID, DoctorFeedback = @Feedback, FeedbackAt = GETDATE()
    WHERE ReportID = @ReportID;
END
GO

-- BEP seans puanı girer (hedef aktif olmalı). Ölçüt kontrolünü trigger yapar.
CREATE OR ALTER PROCEDURE dbo.sp_BEPPuanGir
    @GoalID         INT,
    @ScoredByUserID INT,
    @Score          INT,
    @Note           NVARCHAR(255) = NULL,
    @SessionID      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @IndividualID INT, @durum NVARCHAR(20);
    SELECT @IndividualID = IndividualID, @durum = Status FROM dbo.BEP_Goals WHERE GoalID = @GoalID;

    IF @IndividualID IS NULL
    BEGIN
        ;THROW 50050, N'BEP hedefi bulunamadı.', 1;
    END
    IF @durum <> 'Active'
    BEGIN
        ;THROW 50051, N'Sadece devam eden hedefe puan girilebilir.', 1;
    END
    IF dbo.fn_RolVarMi(@ScoredByUserID, N'Uzman') = 0 AND dbo.fn_RolVarMi(@ScoredByUserID, N'Admin') = 0
    BEGIN
        ;THROW 50052, N'Puanı yalnızca uzman veya yönetici girebilir.', 1;
    END
    IF dbo.fn_YetkiliMi(@ScoredByUserID, @IndividualID) = 0
    BEGIN
        ;THROW 50053, N'Bu birey sizin bakım ekibinizde değil.', 1;
    END
    IF @Score NOT BETWEEN 0 AND 100
    BEGIN
        ;THROW 50054, N'Puan 0 ile 100 arasında olmalı.', 1;
    END

    INSERT INTO dbo.BEP_Scores(GoalID, SessionID, ScoredByUserID, Score, Note)
    VALUES (@GoalID, @SessionID, @ScoredByUserID, @Score, @Note);

    SELECT g.Status AS HedefDurumu FROM dbo.BEP_Goals g WHERE g.GoalID = @GoalID;  -- trigger "Achieved" yapmış olabilir
END
GO

-- Cihaz zimmetle (durumu trigger günceller)
CREATE OR ALTER PROCEDURE dbo.sp_CihazZimmetle
    @EquipmentID      INT,
    @IndividualID     INT,
    @AssignedByUserID INT,
    @Note             NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @durum NVARCHAR(20);
    SELECT @durum = Status FROM dbo.Equipment WHERE EquipmentID = @EquipmentID;

    IF @durum IS NULL
    BEGIN
        ;THROW 50060, N'Cihaz bulunamadı.', 1;
    END
    IF @durum <> 'Available'
    BEGIN
        ;THROW 50061, N'Cihaz boşta değil (zimmetli, bakımda veya kullanım dışı).', 1;
    END
    IF dbo.fn_YetkiliMi(@AssignedByUserID, @IndividualID) = 0
    BEGIN
        ;THROW 50062, N'Bu bireye zimmet verme yetkiniz yok.', 1;
    END

    BEGIN TRANSACTION;
        INSERT INTO dbo.Equipment_Assignments(EquipmentID, IndividualID, AssignedByUserID, AssignedDate, Note)
        VALUES (@EquipmentID, @IndividualID, @AssignedByUserID, CAST(GETDATE() AS DATE), @Note);
    COMMIT TRANSACTION;
END
GO

-- Cihaz iade al (durumu trigger günceller)
CREATE OR ALTER PROCEDURE dbo.sp_CihazIadeAl
    @EquipmentID INT,
    @IadeTarihi  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Equipment_Assignments WHERE EquipmentID = @EquipmentID AND ReturnDate IS NULL)
    BEGIN
        ;THROW 50070, N'Bu cihazın aktif bir zimmet kaydı yok.', 1;
    END

    UPDATE dbo.Equipment_Assignments
    SET ReturnDate = ISNULL(@IadeTarihi, CAST(GETDATE() AS DATE))
    WHERE EquipmentID = @EquipmentID AND ReturnDate IS NULL;
END
GO

-- Bireyin tam raporu: birden fazla sonuç kümesi döner (birey detay ekranının karşılığı)
CREATE OR ALTER PROCEDURE dbo.sp_BireyRaporu
    @IndividualID INT,
    @UserID       INT
AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_YetkiliMi(@UserID, @IndividualID) = 0
    BEGIN
        ;THROW 50080, N'Bu bireyin raporunu görme yetkiniz yok.', 1;
    END

    -- 1) özet
    SELECT * FROM dbo.vw_BireyOzet WHERE IndividualID = @IndividualID;

    -- 2) bakım ekibi
    SELECT u.FullName AS Kisi, c.RelationType AS Iliski, ins.Name AS Kurum
    FROM dbo.Care_Team c
    JOIN dbo.Users u ON u.UserID = c.UserID
    LEFT JOIN dbo.Institution ins ON ins.InstitutionID = u.InstitutionID
    WHERE c.IndividualID = @IndividualID AND u.IsActive = 1;

    -- 3) aktif ilaçlar
    SELECT MedicationName AS Ilac, Dose AS Doz, Frequency AS Siklik, Route AS Yol, StartDate AS Baslangic
    FROM dbo.Medications WHERE IndividualID = @IndividualID AND IsActive = 1;

    -- 4) son 30 gün kriz kayıtları
    SELECT l.IncidentDate AS Tarih, t.TypeName AS Tip, l.SeverityScore AS Siddet, l.Triggers AS Tetikleyiciler
    FROM dbo.Incident_Logs l
    JOIN dbo.Incident_Types t ON t.TypeID = l.TypeID
    WHERE l.IndividualID = @IndividualID AND l.IncidentDate >= DATEADD(DAY, -30, GETDATE())
    ORDER BY l.IncidentDate DESC;

    -- 5) yaklaşan randevular
    SELECT StartTime, EndTime, Uzman, Kurum, Notes FROM dbo.vw_YaklasanRandevular
    WHERE IndividualID = @IndividualID ORDER BY StartTime;

    -- 6) BEP ilerlemesi
    SELECT Hedef, Durum, IlkPuan, SonPuan, Ilerleme, SeansSayisi FROM dbo.vw_BEPIlerleme
    WHERE IndividualID = @IndividualID;

    -- 7) zimmetli cihazlar
    SELECT e.Name AS Cihaz, e.SerialNo, ea.AssignedDate AS ZimmetTarihi, e.MaintenanceDate AS BakimTarihi
    FROM dbo.Equipment_Assignments ea
    JOIN dbo.Equipment e ON e.EquipmentID = ea.EquipmentID
    WHERE ea.IndividualID = @IndividualID AND ea.ReturnDate IS NULL;
END
GO

PRINT N'OGKS veritabanı nesneleri oluşturuldu.';
GO
