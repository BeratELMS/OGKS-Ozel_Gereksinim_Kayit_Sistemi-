namespace OgksApi;

/// <summary>
/// Okuma uçları: GET /api/data?keys=people,ogks_appts,...
/// Her anahtar bir tabloya (veya tablo grubuna) karşılık gelir. Sorgular yalnızca
/// kullanıcının yetkili olduğu bireylerin verisini döndürür (dbo.fn_YetkiliMi).
/// Sütun adları (AS ...) arayüzdeki JavaScript alan adlarıyla aynıdır.
/// </summary>
public static class DataEndpoints
{
    public static void Map(RouteGroupBuilder g)
    {
        g.MapGet("/data", async (string? keys, HttpContext ctx, Db db) =>
        {
            var uid = Auth.Uid(ctx.User);
            var all = Auth.Has(ctx.User, "Admin") ? 1 : 0;
            var result = new Dictionary<string, object?>();
            foreach (var key in (keys ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Distinct())
                result[key] = await Load(key, uid, all, ctx, db);
            return Results.Ok(result);
        });

        // Yönetici: tek bireyin düzenlenebilir tüm bilgileri (TC dahil, sadece yöneticiye)
        g.MapGet("/individuals/{id:int}", async (int id, HttpContext ctx, Db db) =>
        {
            Auth.Require(ctx.User, "Admin");
            var rows = await db.RowsAsync(@"
                SELECT i.IndividualID AS id, i.FullName AS name, i.TCIdentityNumber AS tc,
                       CONVERT(char(10), i.BirthDate, 23) AS birth, i.Gender AS gender, i.Address AS address,
                       i.IsActive AS active, d.DisabilityTypeID AS dt, d.ICDCode AS icd, d.DiagnosisName AS dx,
                       d.SeverityLevel AS severity, CONVERT(char(10), d.DiagnosedDate, 23) AS diagnosed
                FROM dbo.Individuals i
                OUTER APPLY (SELECT TOP 1 * FROM dbo.Diagnosis_Profiles dp
                             WHERE dp.IndividualID = i.IndividualID ORDER BY dp.DiagnosisID) d
                WHERE i.IndividualID = @id", new { id });
            return rows.Count == 0 ? Results.NotFound(new { message = "Birey bulunamadı." }) : Results.Ok(rows[0]);
        });
    }

    private static async Task<object?> Load(string key, int uid, int all, HttpContext ctx, Db db)
    {
        var p = new { uid, all };
        switch (key)
        {
            /* ---------- temel listeler ---------- */
            case "people":
                return await db.RowsAsync(@"
                    SELECT i.IndividualID AS id, i.FullName AS name, d.DisabilityTypeID AS dt,
                           CONVERT(char(10), i.BirthDate, 23) AS birth, i.Gender AS gender,
                           d.DiagnosisName AS dx, d.ICDCode AS icd, d.SeverityLevel AS severity,
                           s.SMAType AS smaType, s.SMN1Deletion AS smaSmn1, s.SMN2CopyCount AS smaSmn2
                    FROM dbo.Individuals i
                    OUTER APPLY (SELECT TOP 1 * FROM dbo.Diagnosis_Profiles dp
                                 WHERE dp.IndividualID = i.IndividualID ORDER BY dp.DiagnosisID) d
                    LEFT JOIN dbo.SMA_Clinical_Details s ON s.DiagnosisID = d.DiagnosisID
                    WHERE i.IsActive = 1 AND dbo.fn_YetkiliMi(@uid, i.IndividualID) = 1
                    ORDER BY i.FullName", p);

            case "meds":
                return await db.RowsAsync(@"
                    SELECT m.MedicationID AS id, m.IndividualID AS person, m.MedicationName AS name,
                           m.Dose AS dose, m.Frequency AS frequency, ISNULL(m.Route, N'') AS route
                    FROM dbo.Medications m
                    WHERE m.IsActive = 1 AND dbo.fn_YetkiliMi(@uid, m.IndividualID) = 1", p);

            case "inctypes":
                return await db.RowsAsync(
                    "SELECT TypeID AS id, DisabilityTypeID AS dt, TypeName AS name FROM dbo.Incident_Types ORDER BY TypeID");

            case "institutions":
                return await db.RowsAsync("SELECT InstitutionID AS id, Name AS name FROM dbo.Institution ORDER BY InstitutionID");

            case "disabilitytypes":
                return await db.RowsAsync(
                    "SELECT DisabilityTypeID AS id, TypeName AS name, Category AS category FROM dbo.Disability_Types ORDER BY DisabilityTypeID");

            case "specialists":   // randevu verilebilecek aktif uzman ve doktorlar
                return await db.RowsAsync(@"
                    SELECT u.UserID AS id, u.Email AS email, u.FullName AS name,
                           STRING_AGG(r.RoleName, ',') AS roles, ins.Name AS inst
                    FROM dbo.Users u
                    JOIN dbo.User_Roles ur ON ur.UserID = u.UserID
                    JOIN dbo.Roles r ON r.RoleID = ur.RoleID
                    LEFT JOIN dbo.Institution ins ON ins.InstitutionID = u.InstitutionID
                    WHERE u.IsActive = 1 AND r.RoleName IN (N'Uzman', N'Doktor')
                    GROUP BY u.UserID, u.Email, u.FullName, ins.Name
                    ORDER BY u.FullName");

            /* ---------- randevu ---------- */
            case "ogks_appts":
                return await db.RowsAsync(@"
                    SELECT a.AppointmentID AS id, a.IndividualID AS person, u.Email AS spec,
                           CONVERT(char(10), a.StartTime, 23) AS [date],
                           CONVERT(char(5), a.StartTime, 108) AS start,
                           CONVERT(char(5), a.EndTime, 108)   AS [end],
                           a.Status AS status, ISNULL(a.Notes, N'') AS note
                    FROM dbo.Appointments a
                    JOIN dbo.Users u ON u.UserID = a.SpecialistUserID
                    WHERE dbo.fn_YetkiliMi(@uid, a.IndividualID) = 1 OR a.SpecialistUserID = @uid", p);

            /* ---------- kriz ---------- */
            case "ogks_incidents":
                return await db.RowsAsync(@"
                    SELECT l.IncidentID AS id, l.IndividualID AS person, l.TypeID AS [type],
                           l.SeverityScore AS sev, ISNULL(l.Triggers, N'') AS trig, u.FullName AS [by],
                           CONVERT(char(19), l.IncidentDate, 126) AS [at], ISNULL(l.Description, N'') AS [desc]
                    FROM dbo.Incident_Logs l
                    JOIN dbo.Users u ON u.UserID = l.LoggedByUserID
                    WHERE dbo.fn_YetkiliMi(@uid, l.IndividualID) = 1", p);

            /* ---------- yan etki ---------- */
            case "ogks_side_effects":
                return await db.RowsAsync(@"
                    SELECT s.ReportID AS id, s.MedicationID AS med, ru.FullName AS [by], s.Severity AS severity,
                           s.Description AS [desc], CONVERT(char(19), s.ReportedAt, 126) AS [at],
                           du.FullName AS doctor, s.DoctorFeedback AS feedback,
                           CONVERT(char(19), s.FeedbackAt, 126) AS fbAt
                    FROM dbo.Side_Effect_Reports s
                    JOIN dbo.Medications m ON m.MedicationID = s.MedicationID
                    JOIN dbo.Users ru      ON ru.UserID = s.ReportedByUserID
                    LEFT JOIN dbo.Users du ON du.UserID = s.DoctorUserID
                    WHERE dbo.fn_YetkiliMi(@uid, m.IndividualID) = 1", p);

            /* ---------- BEP ---------- */
            case "ogks_bep":
                return new
                {
                    goals = await db.RowsAsync(@"
                        SELECT g.GoalID AS id, g.IndividualID AS person, g.Title AS title,
                               ISNULL(g.Description, N'') AS [desc],
                               CONVERT(char(10), g.StartDate, 23) AS start, CONVERT(char(10), g.TargetDate, 23) AS target,
                               g.Status AS status, u.FullName AS [by]
                        FROM dbo.BEP_Goals g
                        JOIN dbo.Users u ON u.UserID = g.CreatedByUserID
                        WHERE dbo.fn_YetkiliMi(@uid, g.IndividualID) = 1", p),
                    scores = await db.RowsAsync(@"
                        SELECT s.ScoreID AS id, s.GoalID AS goal, s.Score AS score, ISNULL(s.Note, N'') AS note,
                               u.FullName AS [by], CONVERT(char(10), s.ScoreDate, 23) AS [date]
                        FROM dbo.BEP_Scores s
                        JOIN dbo.BEP_Goals g ON g.GoalID = s.GoalID
                        JOIN dbo.Users u     ON u.UserID = s.ScoredByUserID
                        WHERE dbo.fn_YetkiliMi(@uid, g.IndividualID) = 1", p)
                };

            /* ---------- SMA ---------- */
            case "ogks_sma":
                return new
                {
                    resp = await db.RowsAsync(@"
                        SELECT r.RespLogID AS id, r.IndividualID AS person, r.SpO2 AS spo2, r.NIVHours AS niv,
                               CAST(ISNULL(r.CoughAssistUsed, 0) AS bit) AS cough, ISNULL(r.Notes, N'') AS note,
                               u.FullName AS [by], CONVERT(char(19), r.LogDate, 126) AS [at]
                        FROM dbo.Respiratory_Logs r
                        JOIN dbo.Users u ON u.UserID = r.LoggedByUserID
                        WHERE r.SpO2 IS NOT NULL AND dbo.fn_YetkiliMi(@uid, r.IndividualID) = 1", p),
                    func = await db.RowsAsync(@"
                        SELECT f.AssessmentID AS id, f.IndividualID AS person, f.ScaleName AS scale, f.Score AS score,
                               CONVERT(char(10), f.AssessmentDate, 23) AS [date], u.FullName AS [by],
                               ISNULL(f.Notes, N'') AS note
                        FROM dbo.Functional_Assessments f
                        JOIN dbo.Users u ON u.UserID = f.AssessedByUserID
                        WHERE dbo.fn_YetkiliMi(@uid, f.IndividualID) = 1", p),
                    treat = await db.RowsAsync(@"
                        SELECT t.ScheduleID AS id, t.IndividualID AS person, t.TreatmentName AS name,
                               ISNULL(t.Route, N'') AS route, CONVERT(char(10), t.DoseDate, 23) AS [date],
                               CONVERT(char(10), t.NextDoseDate, 23) AS [next], t.Status AS status
                        FROM dbo.Treatment_Schedules t
                        WHERE dbo.fn_YetkiliMi(@uid, t.IndividualID) = 1", p)
                };

            /* ---------- cihaz (yönetici ve uzman hepsini, diğerleri kendi bireylerininkini görür) ---------- */
            case "ogks_equipment":
            {
                var eqAll = Auth.Has(ctx.User, "Admin", "Uzman") ? 1 : 0;
                var ep = new { uid, all = eqAll };
                return new
                {
                    items = await db.RowsAsync(@"
                        SELECT e.EquipmentID AS id, e.Name AS name, e.Type AS [type], ISNULL(e.SerialNo, N'-') AS serial,
                               e.Status AS status, CONVERT(char(10), e.MaintenanceDate, 23) AS maint
                        FROM dbo.Equipment e
                        WHERE @all = 1 OR EXISTS (SELECT 1 FROM dbo.Equipment_Assignments a
                                                  WHERE a.EquipmentID = e.EquipmentID
                                                    AND dbo.fn_YetkiliMi(@uid, a.IndividualID) = 1)", ep),
                    assigns = await db.RowsAsync(@"
                        SELECT a.AssignmentID AS id, a.EquipmentID AS eq, a.IndividualID AS person,
                               CONVERT(char(10), a.AssignedDate, 23) AS [from], CONVERT(char(10), a.ReturnDate, 23) AS [to],
                               u.FullName AS [by], ISNULL(a.Note, N'') AS note
                        FROM dbo.Equipment_Assignments a
                        JOIN dbo.Users u ON u.UserID = a.AssignedByUserID
                        WHERE @all = 1 OR dbo.fn_YetkiliMi(@uid, a.IndividualID) = 1", ep)
                };
            }

            /* ---------- kullanıcılar (yönetici hepsini; diğerleri ortak bireylerin bakım ekibini görür) ---------- */
            case "ogks_users":
            {
                var rows = await db.RowsAsync(@"
                    SELECT u.UserID AS id, u.FullName AS name,
                           CASE WHEN @all = 1 THEN u.Email END AS email,
                           (SELECT TOP 1 r.RoleName FROM dbo.User_Roles ur JOIN dbo.Roles r ON r.RoleID = ur.RoleID
                            WHERE ur.UserID = u.UserID ORDER BY r.RoleID) AS [role],
                           u.InstitutionID AS inst, CAST(ISNULL(u.IsActive, 1) AS bit) AS active,
                           (SELECT STRING_AGG(CAST(c.IndividualID AS varchar(10)), ',') FROM dbo.Care_Team c
                            WHERE c.UserID = u.UserID AND (@all = 1 OR dbo.fn_YetkiliMi(@uid, c.IndividualID) = 1)) AS careIds
                    FROM dbo.Users u
                    WHERE @all = 1 OR EXISTS (SELECT 1 FROM dbo.Care_Team c
                                              WHERE c.UserID = u.UserID AND dbo.fn_YetkiliMi(@uid, c.IndividualID) = 1)
                    ORDER BY u.UserID", p);
                foreach (var r in rows)
                {
                    var ids = (r["careIds"] as string ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries)
                        .Select(int.Parse).Distinct().ToList();
                    r["care"] = (r["role"] as string) == "Admin" ? null : ids;
                    r.Remove("careIds");
                }
                return rows;
            }

            default:
                throw new ApiException(400, "Bilinmeyen veri anahtarı: " + key);
        }
    }
}
