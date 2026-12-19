/* =====================================================
   OGKS - BEP ÖRNEK VERİSİ
   OGKS_SampleData.sql çalıştırıldıktan SONRA bir kez çalıştırılır.
   (Bireyler ve kullanıcılar o dosyadan gelir.)
   ===================================================== */
USE OGKS_DB;
GO

IF NOT EXISTS (SELECT 1 FROM Individuals) OR EXISTS (SELECT 1 FROM BEP_Goals)
BEGIN
    RAISERROR(N'Önce OGKS_SampleData.sql çalıştırılmalı ve BEP tabloları boş olmalı.', 16, 1);
    SET NOEXEC ON;
END
GO

DECLARE @today DATETIME = CAST(CAST(GETDATE() AS DATE) AS DATETIME);

-- Hedefler (GoalID 1-7). Durumlar: Active, Achieved, Paused, Dropped
INSERT INTO BEP_Goals(IndividualID, CreatedByUserID, Title, Description, StartDate, TargetDate, Status) VALUES
(1, 3, N'Sırasını bekleyebilme', N'Grup etkinliğinde ipucu olmadan 2 dakika sırasını bekler.', DATEADD(DAY, -70, @today), DATEADD(DAY, 50, @today), 'Active'),
(1, 3, N'Göz teması kurma', N'Selamlaşmada en az 3 saniye göz teması kurar.', DATEADD(DAY, -120, @today), DATEADD(DAY, -30, @today), 'Achieved'),
(4, 3, N'Aktivite geçişinde görsel zamanlayıcı kullanma', N'Zamanlayıcı bittiğinde ağlamadan sonraki etkinliğe geçer.', DATEADD(DAY, -50, @today), DATEADD(DAY, 70, @today), 'Active'),
(4, 3, N'İki kelimelik cümle kurma', N'İsteklerini iki kelimelik cümleyle ifade eder (örn. "su ver").', DATEADD(DAY, -60, @today), DATEADD(DAY, 60, @today), 'Active'),
(3, 3, N'20 TL''ye kadar alışveriş hesabı', N'Oyun markette 20 TL''ye kadar ödeme yapar ve para üstünü hesaplar.', DATEADD(DAY, -80, @today), DATEADD(DAY, 40, @today), 'Active'),
(3, 3, N'Bağımsız el yıkama', N'Adım kartlarına bakarak el yıkamayı bağımsız tamamlar.', DATEADD(DAY, -90, @today), DATEADD(DAY, 20, @today), 'Paused'),
(2, 1, N'Tablet iletişim panosuyla istek bildirme', N'Parmak veya göz hareketiyle panodan en az 5 isteği seçer.', DATEADD(DAY, -40, @today), DATEADD(DAY, 80, @today), 'Active');

-- Seans puanları (0-100). Başarı ölçütü: 80 puan
INSERT INTO BEP_Scores(GoalID, ScoredByUserID, Score, Note, ScoreDate) VALUES
(1, 3, 35, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -63, @today))),
(1, 3, 40, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -56, @today))),
(1, 3, 42, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -49, @today))),
(1, 3, 50, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -42, @today))),
(1, 3, 55, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -35, @today))),
(1, 3, 61, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -28, @today))),
(1, 3, 64, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -14, @today))),
(1, 3, 70, N'İpucu olmadan 2 dk bekledi, bir kez sözel hatırlatma gerekti.', DATEADD(MINUTE, 11*60, DATEADD(DAY, -7, @today))),
(2, 3, 30, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -112, @today))),
(2, 3, 42, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -98, @today))),
(2, 3, 55, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -84, @today))),
(2, 3, 68, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -70, @today))),
(2, 3, 77, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -56, @today))),
(2, 3, 85, N'Ölçüt üç seans üst üste karşılandı, hedef tamamlandı.', DATEADD(MINUTE, 11*60, DATEADD(DAY, -42, @today))),
(3, 3, 20, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -45, @today))),
(3, 3, 25, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -38, @today))),
(3, 3, 35, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -31, @today))),
(3, 3, 38, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -24, @today))),
(3, 3, 45, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -17, @today))),
(3, 3, 52, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -10, @today))),
(3, 3, 49, N'Yorgun bir gündü, puan biraz düştü.', DATEADD(MINUTE, 11*60, DATEADD(DAY, -3, @today))),
(4, 3, 40, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -55, @today))),
(4, 3, 45, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -41, @today))),
(4, 3, 44, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -27, @today))),
(4, 3, 58, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -13, @today))),
(5, 3, 50, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -77, @today))),
(5, 3, 55, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -63, @today))),
(5, 3, 60, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -49, @today))),
(5, 3, 58, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -35, @today))),
(5, 3, 66, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -21, @today))),
(5, 3, 72, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -7, @today))),
(6, 3, 60, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -84, @today))),
(6, 3, 62, N'Okul tatili nedeniyle ara verildi.', DATEADD(MINUTE, 11*60, DATEADD(DAY, -70, @today))),
(7, 1, 30, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -35, @today))),
(7, 1, 38, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -28, @today))),
(7, 1, 46, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -14, @today))),
(7, 1, 55, NULL, DATEADD(MINUTE, 11*60, DATEADD(DAY, -5, @today)));

PRINT N'BEP örnek verisi yüklendi.';
GO

-- =====================================================
-- ÖRNEK SORGULAR
-- =====================================================

-- 1) Her hedefin ilk puanı, son puanı ve ilerlemesi
WITH p AS (
    SELECT s.GoalID, s.Score,
           ROW_NUMBER() OVER (PARTITION BY s.GoalID ORDER BY s.ScoreDate)      AS ilk,
           ROW_NUMBER() OVER (PARTITION BY s.GoalID ORDER BY s.ScoreDate DESC) AS son,
           COUNT(*)     OVER (PARTITION BY s.GoalID)                           AS seans
    FROM BEP_Scores s
)
SELECT i.FullName AS Birey, g.Title AS Hedef, g.Status AS Durum,
       MAX(CASE WHEN p.ilk = 1 THEN p.Score END) AS IlkPuan,
       MAX(CASE WHEN p.son = 1 THEN p.Score END) AS SonPuan,
       MAX(CASE WHEN p.son = 1 THEN p.Score END) - MAX(CASE WHEN p.ilk = 1 THEN p.Score END) AS Ilerleme,
       MAX(p.seans) AS SeansSayisi
FROM BEP_Goals g
JOIN Individuals i ON i.IndividualID = g.IndividualID
LEFT JOIN p        ON p.GoalID = g.GoalID
GROUP BY i.FullName, g.Title, g.Status
ORDER BY i.FullName, Ilerleme DESC;

-- 2) Başarı ölçütüne (80) yaklaşan aktif hedefler: son puanı 65 ve üzeri
SELECT i.FullName AS Birey, g.Title AS Hedef, s.Score AS SonPuan, s.ScoreDate AS Tarih
FROM BEP_Goals g
JOIN Individuals i ON i.IndividualID = g.IndividualID
CROSS APPLY (SELECT TOP 1 Score, ScoreDate FROM BEP_Scores
             WHERE GoalID = g.GoalID ORDER BY ScoreDate DESC) s
WHERE g.Status = 'Active' AND s.Score >= 65
ORDER BY s.Score DESC;
GO

SET NOEXEC OFF;
GO
