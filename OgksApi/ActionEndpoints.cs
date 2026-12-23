using System.Globalization;
using System.Security.Claims;

namespace OgksApi;

/* İstek gövdeleri (JSON alan adları küçük harfle gelir: person, spec, date ...) */
public record ApptBody(int Person, string? Spec, string? Date, string? Start, int Duration, string? Note);
public record StatusBody(string? Status);
public record IncidentBody(int Person, int Type, int Sev, string? Trig, string? At, string? Desc);
public record SideEffectBody(int Med, int Severity, string? Desc);
public record ReplyBody(string? Feedback);
public record GoalBody(int Person, string? Title, string? Desc, string? Target);
public record ScoreBody(int Goal, int Score, string? Note, string? Date);
public record RespBody(int Person, int Spo2, decimal? Niv, bool Cough, string? Note);
public record FuncBody(int Person, string? Scale, decimal Score, string? Date, string? Note);
public record AssignBody(int Person, string? Date, string? Note);
public record MaintBody(string? Action);
public record EquipmentBody(string? Name, string? Type, string? Serial, string? Maint);
public record UserBody(string? Name, string? Email, string? Role, int? Inst, List<int>? Care);
public record ActiveBody(bool Active);
public record CareBody(List<int>? Care);
public record IndividualBody(string? Name, string? Tc, string? Birth, string? Gender, string? Address,
                             int? Dt, string? Icd, string? Dx, string? Severity);

/// <summary>Kayıt ekleyen / değiştiren uçlar. İş kurallarının çoğu stored procedure ve trigger'lardadır.</summary>
public static class ActionEndpoints
{
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    static DateTime ParseDate(string? s, string alan) =>
        DateTime.TryParseExact(s, "yyyy-MM-dd", Inv, DateTimeStyles.None, out var d)
            ? d : throw new ApiException(400, alan + " geçerli bir tarih değil.");

    static DateTime ParseDateTime(string? s, string alan) =>
        DateTime.TryParseExact(s, new[] { "yyyy-MM-ddTHH:mm", "yyyy-MM-ddTHH:mm:ss", "yyyy-MM-dd HH:mm" },
            Inv, DateTimeStyles.None, out var d)
            ? d : throw new ApiException(400, alan + " geçerli bir tarih ve saat değil.");

    static string? Clean(string? s, int max)
    {
        if (string.IsNullOrWhiteSpace(s)) return null;
        s = s.Trim();
        return s.Length > max ? s[..max] : s;
    }

    static int Uid(ClaimsPrincipal u) => Auth.Uid(u);

    public static void Map(RouteGroupBuilder g)
    {
        /* =================== RANDEVU =================== */

        // Yeni randevu -> dbo.sp_RandevuOlustur (çalışma saati, geçmiş tarih ve çakışma kontrolü procedure'de)
        g.MapPost("/appointments", async (ApptBody b, HttpContext ctx, Db db) =>
        {
            var uid = Uid(ctx.User);
            await Auth.RequireIndividual(db, uid, b.Person);
            var spec = await db.RowsAsync("SELECT UserID, InstitutionID FROM dbo.Users WHERE Email = @e AND IsActive = 1",
                new { e = b.Spec ?? "" });
            if (spec.Count == 0) throw new ApiException(400, "Uzman bulunamadı.");
            if (Auth.Has(ctx.User, "Uzman", "Doktor") && !Auth.Has(ctx.User, "Admin") && (int)spec[0]["UserID"]! != uid)
                throw new ApiException(403, "Uzman ve doktorlar yalnızca kendi adlarına randevu oluşturabilir.");

            var start = ParseDateTime(b.Date + " " + b.Start, "Randevu zamanı");
            var id = await db.ProcAsync("dbo.sp_RandevuOlustur", new
            {
                IndividualID = b.Person,
                SpecialistUserID = (int)spec[0]["UserID"]!,
                StartTime = start,
                SureDakika = b.Duration,
                InstitutionID = spec[0]["InstitutionID"],
                Notes = Clean(b.Note, 255)
            }, "YeniRandevuID");
            return Results.Ok(new { id });
        });

        // Durum değiştir -> dbo.sp_RandevuDurumGuncelle ("Completed" ise seans kaydını da açar)
        g.MapPost("/appointments/{id:int}/status", async (int id, StatusBody b, HttpContext ctx, Db db) =>
        {
            var uid = Uid(ctx.User);
            var a = await db.RowsAsync("SELECT IndividualID, SpecialistUserID FROM dbo.Appointments WHERE AppointmentID = @id", new { id });
            if (a.Count == 0) throw new ApiException(404, "Randevu bulunamadı.");
            var isSpec = (int)a[0]["SpecialistUserID"]! == uid;
            if (!Auth.Has(ctx.User, "Admin") && !isSpec)
            {
                if (b.Status != "Cancelled") throw new ApiException(403, "Bu durumu yalnızca randevunun uzmanı değiştirebilir.");
                await Auth.RequireIndividual(db, uid, (int)a[0]["IndividualID"]!);
            }
            await db.ProcAsync("dbo.sp_RandevuDurumGuncelle", new { AppointmentID = id, YeniDurum = b.Status ?? "" });
            return Results.Ok();
        });

        /* =================== KRİZ =================== */

        // -> dbo.sp_KrizKaydet (yetki ve kriz tipinin tanıyla uyumu procedure'de)
        g.MapPost("/incidents", async (IncidentBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Veli", "Uzman");
            await db.ProcAsync("dbo.sp_KrizKaydet", new
            {
                IndividualID = b.Person,
                TypeID = b.Type,
                LoggedByUserID = Uid(ctx.User),
                SeverityScore = b.Sev,
                Triggers = Clean(b.Trig, 255),
                Description = Clean(b.Desc, 4000),
                IncidentDate = ParseDateTime(b.At, "Kriz zamanı")
            });
            return Results.Ok();
        });

        /* =================== İLAÇ VE YAN ETKİ =================== */

        g.MapPost("/side-effects", async (SideEffectBody b, HttpContext ctx, Db db) =>
        {
            await db.ProcAsync("dbo.sp_YanEtkiBildir", new
            {
                MedicationID = b.Med,
                ReportedByUserID = Uid(ctx.User),
                Severity = b.Severity,
                Description = Clean(b.Desc, 4000)
            });
            return Results.Ok();
        });

        g.MapPost("/side-effects/{id:int}/reply", async (int id, ReplyBody b, HttpContext ctx, Db db) =>
        {
            if ((Clean(b.Feedback, 4000) ?? "").Length < 5) throw new ApiException(400, "Yanıt çok kısa.");
            await db.ProcAsync("dbo.sp_YanEtkiYanitla", new
            {
                ReportID = id,
                DoctorUserID = Uid(ctx.User),
                Feedback = Clean(b.Feedback, 4000)
            });
            return Results.Ok();
        });

        /* =================== BEP =================== */

        g.MapPost("/bep/goals", async (GoalBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Uzman");
            var uid = Uid(ctx.User);
            await Auth.RequireIndividual(db, uid, b.Person);
            var title = Clean(b.Title, 150);
            if (title == null || title.Length < 3) throw new ApiException(400, "Hedefi yazın (en az 3 karakter).");
            var target = ParseDate(b.Target, "Hedef tarihi");
            if (target <= DateTime.Today) throw new ApiException(400, "Hedef tarihi bugünden sonra olmalı.");
            var id = await db.ScalarAsync(@"
                INSERT INTO dbo.BEP_Goals(IndividualID, CreatedByUserID, Title, Description, StartDate, TargetDate, Status)
                OUTPUT INSERTED.GoalID
                VALUES (@pid, @uid, @title, @desc, CAST(GETDATE() AS DATE), @target, 'Active')",
                new { pid = b.Person, uid, title, desc = Clean(b.Desc, 500), target });
            return Results.Ok(new { id });
        });

        g.MapPost("/bep/goals/{id:int}/status", async (int id, StatusBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Uzman");
            if (b.Status is not ("Active" or "Achieved" or "Paused" or "Dropped")) throw new ApiException(400, "Geçersiz durum.");
            var pid = await db.ScalarAsync("SELECT IndividualID FROM dbo.BEP_Goals WHERE GoalID = @id", new { id });
            if (pid is not int person) throw new ApiException(404, "Hedef bulunamadı.");
            await Auth.RequireIndividual(db, Uid(ctx.User), person);
            await db.ExecAsync("UPDATE dbo.BEP_Goals SET Status = @s WHERE GoalID = @id", new { s = b.Status, id });
            return Results.Ok();
        });

        // -> dbo.sp_BEPPuanGir (3 seans üst üste 80+ ise trigger hedefi "Achieved" yapar)
        g.MapPost("/bep/scores", async (ScoreBody b, HttpContext ctx, Db db) =>
        {
            var date = ParseDate(b.Date, "Tarih");
            if (date > DateTime.Today) throw new ApiException(400, "Gelecek bir tarihe puan girilemez.");
            var start = await db.ScalarAsync("SELECT StartDate FROM dbo.BEP_Goals WHERE GoalID = @id", new { id = b.Goal });
            if (start is DateTime s && date < s) throw new ApiException(400, "Tarih, hedefin başlangıcından önce olamaz.");
            await db.ProcAsync("dbo.sp_BEPPuanGir", new
            {
                GoalID = b.Goal,
                ScoredByUserID = Uid(ctx.User),
                Score = b.Score,
                Note = Clean(b.Note, 255),
                ScoreDate = date.AddHours(12)
            });
            return Results.Ok();
        });

        /* =================== SMA =================== */

        g.MapPost("/sma/resp", async (RespBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Veli", "Doktor");
            var uid = Uid(ctx.User);
            await Auth.RequireIndividual(db, uid, b.Person);
            if (b.Spo2 is < 50 or > 100) throw new ApiException(400, "SpO2 50 ile 100 arasında olmalı.");
            if (b.Niv is < 0 or > 24) throw new ApiException(400, "NIV süresi 0 ile 24 saat arasında olmalı.");
            await db.ExecAsync(@"
                INSERT INTO dbo.Respiratory_Logs(IndividualID, LoggedByUserID, SpO2, NIVHours, CoughAssistUsed, Notes)
                VALUES (@pid, @uid, @spo2, @niv, @cough, @note)",
                new { pid = b.Person, uid, spo2 = b.Spo2, niv = b.Niv, cough = b.Cough, note = Clean(b.Note, 255) });
            return Results.Ok();
        });

        g.MapPost("/sma/func", async (FuncBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Doktor");
            var uid = Uid(ctx.User);
            await Auth.RequireIndividual(db, uid, b.Person);
            var max = b.Scale switch { "HFMSE" => 66m, "RULM" => 37m, "CHOP INTEND" => 64m, "6MWT" => 1000m, _ => -1m };
            if (max < 0) throw new ApiException(400, "Geçersiz ölçek.");
            if (b.Score < 0 || b.Score > max) throw new ApiException(400, $"{b.Scale} puanı 0 ile {max:0} arasında olmalı.");
            var date = ParseDate(b.Date, "Tarih");
            if (date > DateTime.Today) throw new ApiException(400, "Gelecek bir tarih seçilemez.");
            await db.ExecAsync(@"
                INSERT INTO dbo.Functional_Assessments(IndividualID, AssessedByUserID, ScaleName, Score, AssessmentDate, Notes)
                VALUES (@pid, @uid, @scale, @score, @date, @note)",
                new { pid = b.Person, uid, scale = b.Scale, score = b.Score, date, note = Clean(b.Note, 255) });
            return Results.Ok();
        });

        // Planlı dozu "uygulandı" yap ve 4 ay (120 gün) sonrasına yeni doz planla (tek transaction)
        g.MapPost("/sma/treat/{id:int}/done", async (int id, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Doktor");
            var t = await db.RowsAsync(@"SELECT IndividualID, MedicationID, TreatmentName, Route, DoseDate, Status
                                         FROM dbo.Treatment_Schedules WHERE ScheduleID = @id", new { id });
            if (t.Count == 0) throw new ApiException(404, "Tedavi kaydı bulunamadı.");
            await Auth.RequireIndividual(db, Uid(ctx.User), (int)t[0]["IndividualID"]!);
            if ((string?)t[0]["Status"] != "Planned") throw new ApiException(400, "Bu doz zaten işlenmiş.");
            if ((DateTime)t[0]["DoseDate"]! > DateTime.Today) throw new ApiException(400, "Planlanan tarihi gelmemiş doz işaretlenemez.");
            await db.TxAsync(async (c, tx) =>
            {
                await db.ExecAsync(@"UPDATE dbo.Treatment_Schedules
                                     SET Status = 'Done', DoseDate = CAST(GETDATE() AS DATE),
                                         NextDoseDate = DATEADD(DAY, 120, CAST(GETDATE() AS DATE))
                                     WHERE ScheduleID = @id", new { id }, c, tx);
                await db.ExecAsync(@"INSERT INTO dbo.Treatment_Schedules(IndividualID, MedicationID, TreatmentName, Route, DoseDate, Status)
                                     VALUES (@pid, @mid, @name, @route, DATEADD(DAY, 120, CAST(GETDATE() AS DATE)), 'Planned')",
                    new { pid = t[0]["IndividualID"], mid = t[0]["MedicationID"], name = t[0]["TreatmentName"], route = t[0]["Route"] }, c, tx);
            });
            return Results.Ok();
        });

        /* =================== CİHAZ ZİMMET =================== */

        // -> dbo.sp_CihazZimmetle (cihaz durumunu trigger günceller)
        g.MapPost("/equipment/{id:int}/assign", async (int id, AssignBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Uzman");
            var date = ParseDate(b.Date, "Teslim tarihi");
            if (date > DateTime.Today) throw new ApiException(400, "Teslim tarihi bugün veya geçmiş bir tarih olmalı.");
            await db.ProcAsync("dbo.sp_CihazZimmetle", new
            {
                EquipmentID = id,
                IndividualID = b.Person,
                AssignedByUserID = Uid(ctx.User),
                Note = Clean(b.Note, 255),
                AssignedDate = date
            });
            return Results.Ok();
        });

        // -> dbo.sp_CihazIadeAl
        g.MapPost("/equipment/{id:int}/return", async (int id, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Uzman");
            if (!Auth.Has(ctx.User, "Admin"))
            {
                var pid = await db.ScalarAsync("SELECT IndividualID FROM dbo.Equipment_Assignments WHERE EquipmentID = @id AND ReturnDate IS NULL", new { id });
                if (pid is int person) await Auth.RequireIndividual(db, Uid(ctx.User), person);
            }
            await db.ProcAsync("dbo.sp_CihazIadeAl", new { EquipmentID = id });
            return Results.Ok();
        });

        g.MapPost("/equipment/{id:int}/maintenance", async (int id, MaintBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin", "Uzman");
            var n = b.Action switch
            {
                "send" => await db.ExecAsync("UPDATE dbo.Equipment SET Status = 'Maintenance' WHERE EquipmentID = @id AND Status = 'Available'", new { id }),
                "done" => await db.ExecAsync(@"UPDATE dbo.Equipment SET Status = 'Available',
                                                MaintenanceDate = DATEADD(DAY, 180, CAST(GETDATE() AS DATE))
                                               WHERE EquipmentID = @id AND Status = 'Maintenance'", new { id }),
                _ => throw new ApiException(400, "Geçersiz işlem.")
            };
            if (n == 0) throw new ApiException(400, "Cihazın şu anki durumu bu işleme uygun değil.");
            return Results.Ok();
        });

        g.MapPost("/equipment", async (EquipmentBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var name = Clean(b.Name, 150);
            if (name == null || name.Length < 3) throw new ApiException(400, "Cihaz adını yazın.");
            DateTime? maint = string.IsNullOrWhiteSpace(b.Maint) ? null : ParseDate(b.Maint, "Bakım tarihi");
            await db.ExecAsync(@"
                INSERT INTO dbo.Equipment(InstitutionID, Name, Type, SerialNo, Status, MaintenanceDate)
                VALUES ((SELECT InstitutionID FROM dbo.Users WHERE UserID = @uid), @name, @type, @serial, 'Available', @maint)",
                new { uid = Uid(ctx.User), name, type = Clean(b.Type, 50) ?? "Diğer", serial = Clean(b.Serial, 100)?.ToUpperInvariant(), maint });
            return Results.Ok();
        });

        /* =================== KULLANICILAR (yönetici) =================== */

        // Yeni kullanıcı: geçici şifre "test1234" (BCrypt hash olarak saklanır), rol ve bakım ekibi tek transaction'da
        g.MapPost("/users", async (UserBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var name = Clean(b.Name, 100);
            var email = Clean(b.Email, 100)?.ToLowerInvariant();
            if (name == null || name.Length < 3) throw new ApiException(400, "Ad soyad yazın.");
            if (email == null || !email.Contains('@') || !email.Contains('.')) throw new ApiException(400, "Geçerli bir e-posta yazın.");
            if (b.Role is not ("Admin" or "Veli" or "Uzman" or "Doktor")) throw new ApiException(400, "Geçersiz rol.");
            if (b.Role != "Veli" && b.Inst == null) throw new ApiException(400, "Bu rol için kurum seçin.");
            var hash = BCrypt.Net.BCrypt.HashPassword("test1234");
            await db.TxAsync(async (c, tx) =>
            {
                var uid = await db.ScalarAsync(@"
                    INSERT INTO dbo.Users(InstitutionID, FullName, Email, PasswordHash)
                    OUTPUT INSERTED.UserID VALUES (@inst, @name, @email, @hash)",
                    new { inst = b.Inst, name, email, hash }, c, tx);
                await db.ExecAsync("INSERT INTO dbo.User_Roles(UserID, RoleID) SELECT @uid, RoleID FROM dbo.Roles WHERE RoleName = @role",
                    new { uid, role = b.Role }, c, tx);
                if (b.Role != "Admin")
                    foreach (var pid in (b.Care ?? new List<int>()).Distinct())
                        await db.ExecAsync("INSERT INTO dbo.Care_Team(IndividualID, UserID, RelationType) VALUES (@pid, @uid, @rel)",
                            new { pid, uid, rel = b.Role }, c, tx);
            });
            return Results.Ok();
        });

        g.MapPost("/users/{id:int}/active", async (int id, ActiveBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            if (id == Uid(ctx.User)) throw new ApiException(400, "Kendi hesabınızı pasifleştiremezsiniz.");
            await db.ExecAsync("UPDATE dbo.Users SET IsActive = @a WHERE UserID = @id", new { a = b.Active, id });
            return Results.Ok();
        });

        // Bakım ekibini yeniden yaz (sil + ekle, tek transaction)
        g.MapPost("/users/{id:int}/care", async (int id, CareBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var role = await db.ScalarAsync(@"SELECT TOP 1 r.RoleName FROM dbo.User_Roles ur JOIN dbo.Roles r ON r.RoleID = ur.RoleID
                                              WHERE ur.UserID = @id ORDER BY r.RoleID", new { id }) as string;
            if (role == null) throw new ApiException(404, "Kullanıcı bulunamadı.");
            if (role == "Admin") throw new ApiException(400, "Yönetici zaten tüm bireyleri görür.");
            await db.TxAsync(async (c, tx) =>
            {
                await db.ExecAsync("DELETE FROM dbo.Care_Team WHERE UserID = @id", new { id }, c, tx);
                foreach (var pid in (b.Care ?? new List<int>()).Distinct())
                    await db.ExecAsync("INSERT INTO dbo.Care_Team(IndividualID, UserID, RelationType) VALUES (@pid, @id, @rel)",
                        new { pid, id, rel = role }, c, tx);
            });
            return Results.Ok();
        });

        /* =================== BİREYLER (yönetici) =================== */

        g.MapPost("/individuals", async (IndividualBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var v = ValidateIndividual(b);
            int newId = 0;
            await db.TxAsync(async (c, tx) =>
            {
                newId = (int)(await db.ScalarAsync(@"
                    INSERT INTO dbo.Individuals(FullName, TCIdentityNumber, BirthDate, Gender, Address)
                    OUTPUT INSERTED.IndividualID VALUES (@name, @tc, @birth, @gender, @address)",
                    new { v.name, v.tc, v.birth, v.gender, v.address }, c, tx))!;
                await db.ExecAsync(@"
                    INSERT INTO dbo.Diagnosis_Profiles(IndividualID, DisabilityTypeID, ICDCode, DiagnosisName, SeverityLevel)
                    VALUES (@id, @dt, @icd, @dx, @severity)",
                    new { id = newId, v.dt, v.icd, v.dx, v.severity }, c, tx);
            });
            return Results.Ok(new { id = newId });
        });

        g.MapPut("/individuals/{id:int}", async (int id, IndividualBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var v = ValidateIndividual(b);
            await db.TxAsync(async (c, tx) =>
            {
                var n = await db.ExecAsync(@"
                    UPDATE dbo.Individuals SET FullName = @name, TCIdentityNumber = @tc, BirthDate = @birth,
                           Gender = @gender, Address = @address
                    WHERE IndividualID = @id", new { id, v.name, v.tc, v.birth, v.gender, v.address }, c, tx);
                if (n == 0) throw new ApiException(404, "Birey bulunamadı.");
                var dxId = await db.ScalarAsync("SELECT TOP 1 DiagnosisID FROM dbo.Diagnosis_Profiles WHERE IndividualID = @id ORDER BY DiagnosisID",
                    new { id }, c, tx);
                if (dxId is int did)
                    await db.ExecAsync(@"UPDATE dbo.Diagnosis_Profiles SET DisabilityTypeID = @dt, ICDCode = @icd,
                                             DiagnosisName = @dx, SeverityLevel = @severity WHERE DiagnosisID = @did",
                        new { did, v.dt, v.icd, v.dx, v.severity }, c, tx);
                else
                    await db.ExecAsync(@"INSERT INTO dbo.Diagnosis_Profiles(IndividualID, DisabilityTypeID, ICDCode, DiagnosisName, SeverityLevel)
                                         VALUES (@id, @dt, @icd, @dx, @severity)", new { id, v.dt, v.icd, v.dx, v.severity }, c, tx);
            });
            return Results.Ok();
        });

        // Silme yerine pasifleştirme: geçmiş kayıtlar (kriz, ilaç, randevu) korunur
        g.MapPost("/individuals/{id:int}/active", async (int id, ActiveBody b, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            await db.ExecAsync("UPDATE dbo.Individuals SET IsActive = @a WHERE IndividualID = @id", new { a = b.Active, id });
            return Results.Ok();
        });
    }

    static (string name, string tc, DateTime? birth, string? gender, string? address, int dt, string icd, string dx, string? severity)
        ValidateIndividual(IndividualBody b)
    {
        var name = Clean(b.Name, 100);
        if (name == null || name.Length < 3) throw new ApiException(400, "Ad soyad yazın.");
        var tc = (b.Tc ?? "").Trim();
        if (tc.Length != 11 || !tc.All(char.IsDigit)) throw new ApiException(400, "TC kimlik numarası 11 haneli olmalı.");
        DateTime? birth = string.IsNullOrWhiteSpace(b.Birth) ? null : ParseDate(b.Birth, "Doğum tarihi");
        if (birth > DateTime.Today) throw new ApiException(400, "Doğum tarihi gelecekte olamaz.");
        if (b.Dt is not int dt || dt <= 0) throw new ApiException(400, "Engel / hastalık türünü seçin.");
        var icd = Clean(b.Icd, 20);
        var dx = Clean(b.Dx, 150);
        if (icd == null) throw new ApiException(400, "ICD-10 kodunu yazın.");
        if (dx == null) throw new ApiException(400, "Tanı adını yazın.");
        return (name, tc, birth, Clean(b.Gender, 10), Clean(b.Address, 255), dt, icd, dx, Clean(b.Severity, 50));
    }
}
