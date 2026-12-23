# OGKS – Özel Gereksinim Kayıt Sistemi

## 📌 Projenin amacı

OGKS; özel gereksinimli (otizm, zihinsel ve fiziksel yetersizlik) ve **SMA (Spinal Müsküler Atrofi) gibi kronik nöromüsküler hastalığı olan** bireylerin eğitim, sağlık, randevu, kriz, ilaç, solunum ve cihaz takip süreçlerini tek bir çatı altında toplayan ilişkisel bir veritabanı yönetim sistemidir.

Aileler, özel eğitim uzmanları ve doktorlar arasındaki veri dağınıklığını ortadan kaldırarak ortak bir **karar destek** mekanizması oluşturur: veli kriz anını veya ilaç yan etkisini kaydeder, uzman seans puanını girer, doktor aynı bireyin tüm geçmişini tek ekranda görür ve yanıt verir.

## 🖥️ Ekran görüntüleri

| Giriş | Genel bakış (karar destek paneli) |
|---|---|
| ![Giriş](ekran/01-giris.png) | ![Panel](ekran/02-panel.png) |
| **Randevu ve seans** | **BEP ve eğitim** |
| ![Randevu](ekran/03-randevu.png) | ![BEP](ekran/04-bep.png) |
| **Kriz günlüğü** | **İlaç ve yan etki** |
| ![Kriz](ekran/05-kriz.png) | ![İlaç](ekran/06-ilac.png) |
| **SMA takip** | **Cihaz zimmet** |
| ![SMA](ekran/07-sma.png) | ![Cihaz](ekran/08-cihaz.png) |
| **Kullanıcılar ve roller** | **Birey detayı** |
| ![Kullanıcılar](ekran/09-kullanicilar.png) | ![Birey](ekran/10-birey-detay.png) |
| **Birey ekle / düzenle** | |
| ![Birey kaydı](ekran/11-birey-kayit.png) | |

## 🧩 Modüller

| # | Modül | Ekran | Tablolar |
|---|---|---|---|
| 1 | **Kullanıcı ve rol yönetimi (RBAC)** – veli, uzman, doktor ve yönetici yetkileri | `ogks-kullanici.html` | Institution, Users, Roles, User_Roles |
| 2 | **Birey ve profil yönetimi** – temel bilgiler, tanılar (ICD-10), bakım ekibi | `ogks-panel.html`, `ogks-birey.html`, `ogks-birey-kayit.html` | Individuals, Disability_Types, Diagnosis_Profiles, Care_Team |
| 3 | **Eğitim ve dijital BEP** – hedefler, seans puanları, ilerleme grafiği | `ogks-bep.html` | BEP_Goals, BEP_Scores |
| 4 | **Randevu ve seans yönetimi** – planlama, durum takibi, çakışma önleme | `ogks-randevu.html` | Appointments, Sessions |
| 5 | **Kriz ve tetikleyici günlüğü** – şiddet, tetikleyici, karar destek özeti | `ogks-kriz.html` | Incident_Types, Incident_Logs |
| 6 | **İlaç ve yan etki** – bakıcı bildirir, doktor yanıtlar | `ogks-ilac.html` | Medications, Medication_Logs, Side_Effect_Reports |
| 7 | **Materyal ve cihaz zimmet** – zimmet, iade, bakım takibi | `ogks-cihaz.html` | Equipment, Equipment_Assignments |
| 8 | **SMA ve solunum takibi** – SpO2, NIV, HFMSE/RULM, Spinraza takvimi | `ogks-sma.html` | SMA_Clinical_Details, Respiratory_Logs, Functional_Assessments, Treatment_Schedules, Growth_Records |

## 🏗️ Mimari

```
Tarayıcı (HTML + JavaScript)  ──HTTP/JSON──►  OgksApi (C#, ASP.NET Core 8)  ──SQL──►  SQL Server (OGKS_DB)
  ogks-*.html, ogks-ortak.js                   giriş, yetki, /api/... uçları           24 tablo, view, procedure, trigger
```

- Sayfalar veriyi `GET /api/data?keys=...` ile alır; ekledikleri ve değiştirdikleri her kayıt API üzerinden **doğrudan veritabanına** yazılır. Arayüzde eklenen bir kayıt SSMS'te ilgili tabloda hemen görünür.
- Kayıt işlemlerinin çoğu **stored procedure** çağırır (`sp_RandevuOlustur`, `sp_KrizKaydet`, `sp_YanEtkiBildir`, `sp_BEPPuanGir`, `sp_CihazZimmetle` ...). İş kuralı ihlalinde procedure veya trigger'ın `THROW` ettiği Türkçe mesaj, ekranda formun altında gösterilir.
- Giriş: şifre veritabanındaki **BCrypt hash** ile karşılaştırılır, oturum `HttpOnly` çerezle tutulur.
- Yetki iki katmanlıdır: API rolü kontrol eder, veritabanındaki `fn_YetkiliMi` fonksiyonu da kullanıcının yalnızca bakım ekibindeki bireylerin verisini görmesini sağlar.

### API uçları

| Yöntem | Uç | Ne yapar | Veritabanında |
|---|---|---|---|
| POST | `/api/login`, `/api/logout` | Giriş / çıkış | `Users`, `User_Roles`, `Care_Team` |
| GET | `/api/session` | Oturumdaki kullanıcı | |
| GET | `/api/data?keys=...` | Ekranların verisi (yetkiye göre süzülür) | tüm tablolar + `fn_YetkiliMi` |
| POST | `/api/appointments`, `/api/appointments/{id}/status` | Randevu oluştur, durum değiştir | `sp_RandevuOlustur`, `sp_RandevuDurumGuncelle` |
| POST | `/api/incidents` | Kriz kaydı | `sp_KrizKaydet` |
| POST | `/api/side-effects`, `/api/side-effects/{id}/reply` | Yan etki bildir, doktor yanıtı | `sp_YanEtkiBildir`, `sp_YanEtkiYanitla` |
| POST | `/api/bep/goals`, `/api/bep/goals/{id}/status`, `/api/bep/scores` | BEP hedefi, durum, seans puanı | `BEP_Goals`, `sp_BEPPuanGir` + trigger |
| POST | `/api/sma/resp`, `/api/sma/func`, `/api/sma/treat/{id}/done` | Solunum, motor skor, doz | `Respiratory_Logs`, `Functional_Assessments`, `Treatment_Schedules` |
| POST | `/api/equipment/...` | Zimmet, iade, bakım, yeni cihaz | `sp_CihazZimmetle`, `sp_CihazIadeAl` + trigger |
| POST | `/api/users/...` | Kullanıcı ekle, pasifleştir, bakım ekibi | `Users`, `User_Roles`, `Care_Team` (transaction) |
| GET/POST/PUT | `/api/individuals/...` | Birey ekle, düzenle, pasifleştir | `Individuals`, `Diagnosis_Profiles` (transaction) |

## 🗄️ Veritabanı

Microsoft SQL Server üzerinde, veri bütünlüğü için **3. Normal Form (3NF)** kurallarına göre normalize edilmiş **24 tablo**.

- **Bütünlük kuralları:** `FOREIGN KEY` (gerekli yerlerde `ON DELETE CASCADE`), `CHECK` (şiddet 1–10, puan 0–100, SpO2 0–100, TC 11 hane, tarih sırası), `UNIQUE` (e-posta, TC, seri no, bakım ekibi eşleşmesi)
- **Filtrelenmiş unique index'ler:** aynı uzmana aynı saatte iki aktif randevu verilemez; bir cihaz aynı anda yalnızca bir bireyde zimmetli olabilir
- **Performans:** sık sorgulanan yabancı anahtarlara (birey + tarih) index

### ER diyagramı

Yüksek çözünürlüklü görsel: [`ekran/er-diyagrami.png`](ekran/er-diyagrami.png)

```mermaid
erDiagram
    Institution ||--o{ Users : "çalışır"
    Institution ||--o{ Appointments : "yer"
    Institution ||--o{ Equipment : "sahip"
    Users ||--o{ User_Roles : ""
    Roles ||--o{ User_Roles : ""
    Users ||--o{ Care_Team : "bakar"
    Individuals ||--o{ Care_Team : ""
    Individuals ||--o{ Diagnosis_Profiles : "tanı"
    Disability_Types ||--o{ Diagnosis_Profiles : ""
    Diagnosis_Profiles ||--o| SMA_Clinical_Details : "SMA detayı"
    Disability_Types ||--o{ Incident_Types : ""
    Incident_Types ||--o{ Incident_Logs : ""
    Individuals ||--o{ Incident_Logs : "kriz"
    Users ||--o{ Incident_Logs : "kaydeder"
    Individuals ||--o{ Appointments : "randevu"
    Users ||--o{ Appointments : "uzman"
    Appointments ||--o| Sessions : "seans"
    Individuals ||--o{ BEP_Goals : "hedef"
    BEP_Goals ||--o{ BEP_Scores : "puan"
    Sessions |o--o{ BEP_Scores : ""
    Individuals ||--o{ Medications : "ilaç"
    Medications ||--o{ Medication_Logs : "verildi"
    Medications ||--o{ Side_Effect_Reports : "yan etki"
    Equipment ||--o{ Equipment_Assignments : "zimmet"
    Individuals ||--o{ Equipment_Assignments : ""
    Individuals ||--o{ Respiratory_Logs : "solunum"
    Individuals ||--o{ Functional_Assessments : "motor skor"
    Individuals ||--o{ Treatment_Schedules : "tedavi"
    Medications |o--o{ Treatment_Schedules : ""
    Appointments |o--o{ Treatment_Schedules : ""
    Individuals ||--o{ Growth_Records : "boy/kilo"

    Individuals {
        int IndividualID PK
        nvarchar FullName
        nvarchar TCIdentityNumber UK
        date BirthDate
    }
    Users {
        int UserID PK
        int InstitutionID FK
        nvarchar Email UK
        nvarchar PasswordHash
    }
    Appointments {
        int AppointmentID PK
        int IndividualID FK
        int SpecialistUserID FK
        datetime StartTime
        datetime EndTime
        nvarchar Status
    }
    Incident_Logs {
        int IncidentID PK
        int IndividualID FK
        int TypeID FK
        int SeverityScore
        nvarchar Triggers
    }
    BEP_Scores {
        int ScoreID PK
        int GoalID FK
        int SessionID FK
        int Score
    }
    Side_Effect_Reports {
        int ReportID PK
        int MedicationID FK
        int DoctorUserID FK
        nvarchar DoctorFeedback
    }
    Equipment_Assignments {
        int AssignmentID PK
        int EquipmentID FK
        int IndividualID FK
        date ReturnDate
    }
    Respiratory_Logs {
        int RespLogID PK
        int IndividualID FK
        tinyint SpO2
        decimal NIVHours
    }
```

### Veritabanı nesneleri (`database/OGKS_Objects.sql`)

| Tür | Ad | Ne yapar |
|---|---|---|
| Fonksiyon | `fn_Yas` | Doğum tarihinden yaş hesaplar |
| Fonksiyon | `fn_YetkiliMi` | Kullanıcı bu bireyin verisine erişebilir mi (yönetici veya bakım ekibi) |
| Fonksiyon | `fn_RolVarMi` | Kullanıcının aktif rolünü kontrol eder |
| View | `vw_BireyOzet` | Birey başına tanılar, aktif ilaç, 30 günlük kriz, sıradaki randevu, BEP, cihaz |
| View | `vw_YaklasanRandevular` | Planlanmış randevular (birey, uzman, kurum) |
| View | `vw_BekleyenYanEtkiler` | Doktor yanıtı bekleyen bildirimler ve bekleme süresi |
| View | `vw_CihazDurum` | Cihaz kimde, bakım gecikti/yaklaşıyor |
| View | `vw_BEPIlerleme` | Hedef başına ilk/son puan ve ilerleme (`ROW_NUMBER`, `PARTITION BY`) |
| View | `vw_DusukSpO2` | Son 7 günde %94 altı SpO2 ölçümleri |
| Trigger | `trg_Appointments_CakismaKontrol` | Aynı uzman veya bireyin **kısmen örtüşen** randevusunu engeller |
| Trigger | `trg_EquipmentAssignments_Durum` | Zimmet/iade olunca cihaz durumunu günceller, bakımdaki cihazın zimmetlenmesini engeller |
| Trigger | `trg_BEPScores_OlcutKontrol` | Son 3 seans puanı 80+ ise hedefi otomatik "Başarıldı" yapar |
| Procedure | `sp_RandevuOlustur` | Süre, çalışma saati, rol ve çakışma kontrolüyle randevu açar |
| Procedure | `sp_RandevuDurumGuncelle` | Durumu değiştirir, "Tamamlandı" ise seans kaydını aynı transaction'da açar |
| Procedure | `sp_KrizKaydet` | Yetki ve kriz tipinin tanıyla uyumunu kontrol ederek kaydeder |
| Procedure | `sp_YanEtkiBildir` / `sp_YanEtkiYanitla` | Bakıcı bildirir, yalnızca bakım ekibindeki doktor bir kez yanıtlar |
| Procedure | `sp_BEPPuanGir` | Aktif hedefe puan girer |
| Procedure | `sp_CihazZimmetle` / `sp_CihazIadeAl` | Zimmet ve iade işlemleri |
| Procedure | `sp_BireyRaporu` | Bireyin tüm bilgilerini 7 sonuç kümesi olarak döndürür |

Dosyanın sonunda her nesne için çalıştırılabilir **deneme örnekleri** (başarılı ve hata vermesi beklenen durumlar) vardır.

## ⚙️ Kurulum

### 1. Veritabanı (SSMS)

Dosyaları **bu sırayla** çalıştırın:

| Sıra | Dosya | İçerik |
|---|---|---|
| 1 | `database/OGKS_DB.sql` | 24 tablo, kısıtlar ve index'ler |
| 2 | `database/OGKS_SampleData.sql` | Roller, kullanıcılar, bireyler, tanılar, kriz, randevu, ilaç, yan etki |
| 3 | `database/OGKS_SampleData_BEP.sql` | BEP hedefleri ve seans puanları |
| 4 | `database/OGKS_SampleData_Ek.sql` | SMA solunum/motor skor/tedavi verisi, cihazlar, ek kullanıcılar |
| 5 | `database/OGKS_Objects.sql` | Fonksiyon, view, trigger ve stored procedure'ler |

Örnek veri dosyaları tarihleri `GETDATE()`'e göre hesaplar, veri her zaman güncel görünür. Dolu tabloda tekrar çalıştırılırsa kendini durdurur (çift kayıt oluşmaz). Gereken sürüm: **SQL Server 2017 veya üzeri**.

### 2. Sunucu ve arayüz

1. **.NET 8 SDK** kurulu olmalı (komut satırında `dotnet --version` ile kontrol edin).
2. **Bağlantı ayarı gerekmez.** `appsettings.json` içinde bağlantı `"auto"` olarak bırakıldığında sunucu, bilgisayardaki SQL Server kurulumlarını (varsayılan, adlandırılmış, SQLEXPRESS, LocalDB) Windows kimlik doğrulamasıyla sırayla dener ve içinde `OGKS_DB` olanı kullanır. Bulduğu sunucuyu terminale yeşil yazıyla yazar. Otomatik bulamazsa `"auto"` yerine bağlantı cümlesi yazılabilir:
   `Server=localhost\\KURULUMADI;Database=OGKS_DB;Trusted_Connection=True;TrustServerCertificate=True;`
3. Sunucuyu başlatın:
   ```
   cd OgksApi
   dotnet run
   ```
4. Tarayıcıda **http://localhost:5080** adresini açın. Giriş ekranı gelir.

> Sayfalar dosyaya çift tıklanarak değil, sunucu üzerinden açılmalıdır; aksi halde veritabanına bağlanamaz ve ekranda nasıl açılacağı yazar.

| Rol | E-posta | Şifre | Görebildiği bireyler |
|---|---|---|---|
| Yönetici | `admin@test.com` | `admin123` | Tümü |
| Veli | `veli@test.com` | `veli123` | Ayşe, Mehmet |
| Uzman | `uzman@test.com` | `uzman123` | Ayşe, Zeynep, Emre |
| Doktor | `doktor@test.com` | `doktor123` | Mehmet, Zeynep |

Ek örnek kullanıcıların ve yönetici ekranından eklenen yeni kullanıcıların şifresi `test1234`'tür.

**Demo modu:** `appsettings.json` içindeki `"DemoMode": true` iken sayfaların üstünde sarı bir rol çubuğu çıkar; sunumda tek tıkla başka kullanıcının gözünden bakmak için kullanılır. Gerçek kullanımda `false` yapılır, o zaman yalnızca şifreyle giriş yapılabilir.

## 🔐 Rol ve yetki matrisi

| Ekran | Yönetici | Veli | Uzman | Doktor |
|---|:-:|:-:|:-:|:-:|
| Genel bakış, birey detayı | ✅ | ✅ | ✅ | ✅ |
| Randevular | ✅ | ✅ (oluşturur, iptal eder) | ✅ (kendi randevuları) | ✅ (kendi randevuları) |
| BEP ve eğitim | ✅ | 👁️ yalnızca görür | ✅ hedef ve puan girer | – |
| Kriz günlüğü | ✅ | ✅ kayıt girer | ✅ kayıt girer | 👁️ yalnızca görür |
| İlaç ve yan etki | ✅ | ✅ bildirir | – | ✅ yanıtlar |
| SMA takip | ✅ | ✅ solunum kaydı | – | ✅ motor skor, tedavi |
| Cihaz zimmet | ✅ | – | ✅ | – |
| Kullanıcılar | ✅ | – | – | – |

Her rol yalnızca **bakım ekibinde olduğu bireylerin** verisini görür. Aynı kural veritabanında `fn_YetkiliMi` fonksiyonu ile stored procedure'lerde uygulanır.

## 📁 Proje yapısı

```
OGKS_Proje/
├── database/
│   ├── OGKS_DB.sql             # tablolar
│   ├── OGKS_SampleData.sql     # örnek veri (temel)
│   ├── OGKS_SampleData_BEP.sql # örnek veri (BEP)
│   ├── OGKS_SampleData_Ek.sql  # örnek veri (SMA, cihaz, ek kullanıcılar)
│   └── OGKS_Objects.sql        # fonksiyon, view, trigger, stored procedure
├── OgksApi/                    # C# sunucu (ASP.NET Core 8)
│   ├── Program.cs              # başlangıç, giriş/oturum, hata yönetimi, sayfaların sunulması
│   ├── DataEndpoints.cs        # okuma uçları (/api/data)
│   ├── ActionEndpoints.cs      # kayıt uçları (stored procedure çağrıları)
│   ├── Db.cs                   # parametreli SQL yardımcısı, transaction
│   ├── ConnectionFinder.cs     # SQL Server'ı otomatik bulma
│   ├── appsettings.json        # bağlantı cümlesi, port, demo modu
│   └── OgksApi.csproj
├── ogks-giris.html             # giriş
├── ogks-panel.html             # genel bakış ve karar destek paneli
├── ogks-birey.html             # birey detayı
├── ogks-birey-kayit.html       # birey ekle / düzenle (yönetici)
├── ogks-randevu.html           # randevu ve seans
├── ogks-bep.html               # BEP ve eğitim
├── ogks-kriz.html              # kriz günlüğü
├── ogks-ilac.html              # ilaç ve yan etki
├── ogks-sma.html               # SMA takip
├── ogks-cihaz.html             # cihaz zimmet
├── ogks-kullanici.html         # kullanıcılar ve roller
├── ogks-ortak.js               # ortak modül: oturum, API çağrıları, menü, grafik
├── ogks-stil.css               # ortak stil
└── ekran/                      # ekran görüntüleri ve ER diyagramı
```

## 🛡️ Güvenlik ve KVKK

- TC kimlik numarası ve sağlık verisi **özel nitelikli kişisel veridir** (KVKK md. 6). Arayüzde TC numarası listelenmez; yetkisi olmayan kullanıcı başka bireyin adını bile göremez ("Başka birey").
- Şifreler düz metin değil, **BCrypt hash** olarak saklanır.
- Yetki kontrolü veritabanı tarafında da (`fn_YetkiliMi`) yapılır, arayüze güvenilmez.
- Tüm SQL sorguları **parametreli** çalışır (SQL injection'a kapalı); oturum çerezi `HttpOnly` olduğu için JavaScript tarafından okunamaz.
- Sunucu yalnızca `.html`, `.js`, `.css` ve resim dosyalarını dışarı verir; `appsettings.json` ve `.sql` dosyaları tarayıcıdan açılamaz.
- Kullanıcı silinmez, **pasifleştirilir**; geçmiş kayıtlar korunur.
- Sistem acil durum bildirimi için değildir: yüksek şiddetli kriz ve düşük SpO2 girişlerinde ekranda **112** uyarısı gösterilir.

## 🧰 Teknolojiler

Microsoft SQL Server (T-SQL) · C# / ASP.NET Core 8 (Minimal API) · Microsoft.Data.SqlClient · BCrypt.Net · HTML5 · CSS3 · JavaScript (çerçevesiz) · Mermaid (ER diyagramı)
