using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.StaticFiles;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.FileProviders;
using OgksApi;



var builder = WebApplication.CreateBuilder(args);

// "auto" ise bilgisayardaki SQL Server kurulumları denenir, içinde OGKS_DB olan bulunur
var connStr = await ConnectionFinder.FindAsync(builder.Configuration.GetConnectionString("Ogks") ?? "auto");
builder.Services.AddSingleton(new Db(connStr));

builder.Services
    .AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.Cookie.Name = "ogks_oturum";
        o.Cookie.HttpOnly = true;                       // JavaScript çerezi okuyamaz
        o.Cookie.SameSite = SameSiteMode.Strict;
        o.ExpireTimeSpan = TimeSpan.FromHours(8);
        o.Events.OnRedirectToLogin = ctx => { ctx.Response.StatusCode = 401; return Task.CompletedTask; };
        o.Events.OnRedirectToAccessDenied = ctx => { ctx.Response.StatusCode = 403; return Task.CompletedTask; };
    });
builder.Services.AddAuthorization();

var app = builder.Build();

/* ---------- hataları anlaşılır JSON mesajına çevir ---------- */
app.Use(async (ctx, next) =>
{
    try { await next(); }
    catch (ApiException ex) { await Hata(ctx, ex.Status, ex.Message); }
    catch (SqlException ex) when (ex.Number >= 50000)          // stored procedure / trigger içindeki THROW
    { await Hata(ctx, 400, ex.Message); }
    catch (SqlException ex) when (ex.Number is 2627 or 2601)   // UNIQUE ihlali
    { await Hata(ctx, 400, "Bu kayıt zaten var (benzersiz olması gereken bir alan tekrarlandı)."); }
    catch (SqlException ex) when (ex.Number == 547)            // CHECK veya FOREIGN KEY ihlali
    { await Hata(ctx, 400, "Girilen değer veritabanı kurallarına uymuyor (CHECK / FOREIGN KEY)."); }
    catch (SqlException ex)
    {
        app.Logger.LogError(ex, "SQL hatası");
        await Hata(ctx, 500, "Veritabanı hatası: " + ex.Message);
    }
});

static Task Hata(HttpContext ctx, int status, string message)
{
    ctx.Response.StatusCode = status;
    return ctx.Response.WriteAsJsonAsync(new { message });
}

/* ---------- HTML sayfalarını sun (sadece html, js, css, resim) ---------- */
var webRoot = Path.GetFullPath(Path.Combine(builder.Environment.ContentRootPath,
    builder.Configuration["WebRoot"] ?? ".."));
var files = new PhysicalFileProvider(webRoot);
var types = new FileExtensionContentTypeProvider();
types.Mappings.Clear();   // .json, .sql, .cs gibi dosyalar dışarıya verilmez
types.Mappings[".html"] = "text/html; charset=utf-8";
types.Mappings[".js"] = "text/javascript; charset=utf-8";
types.Mappings[".css"] = "text/css; charset=utf-8";
types.Mappings[".png"] = "image/png";
types.Mappings[".svg"] = "image/svg+xml";
types.Mappings[".ico"] = "image/x-icon";
var def = new DefaultFilesOptions { FileProvider = files };
def.DefaultFileNames.Clear();
def.DefaultFileNames.Add("ogks-giris.html");
app.UseDefaultFiles(def);
app.UseStaticFiles(new StaticFileOptions { FileProvider = files, ContentTypeProvider = types });

app.UseAuthentication();
app.UseAuthorization();

/* ---------- oturum uçları ---------- */
var demoMode = app.Configuration.GetValue<bool>("DemoMode");
var dummyHash = BCrypt.Net.BCrypt.HashPassword("kullanici-yok");   // olmayan e-postada da aynı sürede cevap için
var api = app.MapGroup("/api");

api.MapPost("/login", async (LoginBody b, HttpContext ctx, Db db) =>
{
    if (string.IsNullOrWhiteSpace(b.Email) || string.IsNullOrEmpty(b.Password))
        throw new ApiException(400, "E-posta ve şifre gerekli.");

    var rows = await db.RowsAsync(
        "SELECT UserID, PasswordHash, IsActive FROM dbo.Users WHERE Email = @email",
        new { email = b.Email.Trim().ToLowerInvariant() });
    var hash = rows.Count > 0 ? rows[0]["PasswordHash"] as string ?? dummyHash : dummyHash;
    bool ok;
    try { ok = BCrypt.Net.BCrypt.Verify(b.Password, hash); } catch { ok = false; }   // hash bozuksa giriş yok

    if (rows.Count == 0 || !ok) throw new ApiException(401, "E-posta veya şifre hatalı.");
    if (rows[0]["IsActive"] is false) throw new ApiException(403, "Hesabınız pasif. Kurum yöneticinizle görüşün.");

    var user = await Auth.SessionUser(db, (int)rows[0]["UserID"]!);
    await Auth.SignIn(ctx, user);
    return Results.Ok(user);
});

api.MapPost("/logout", async (HttpContext ctx) =>
{
    await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    return Results.Ok();
});

// Sayfalar açılırken çağrılır: oturumdaki kullanıcı (yoksa null) ve demo bilgisi
api.MapGet("/session", async (HttpContext ctx, Db db) =>
{
    object? user = null;
    if (ctx.User.Identity?.IsAuthenticated == true)
    {
        var u = await Auth.SessionUser(db, Auth.Uid(ctx.User));
        if (u.Active) user = u;
        else await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
    List<Dictionary<string, object?>>? demoUsers = null;
    if (demoMode)
        demoUsers = await db.RowsAsync(@"
            SELECT u.Email AS email, u.FullName AS name,
                   (SELECT STRING_AGG(r.RoleName, ',') FROM dbo.User_Roles ur
                    JOIN dbo.Roles r ON r.RoleID = ur.RoleID WHERE ur.UserID = u.UserID) AS roles
            FROM dbo.Users u
            WHERE u.IsActive = 1
            ORDER BY u.UserID");
    return Results.Ok(new { user, demo = demoMode, demoUsers });
});

// Sadece DemoMode açıkken: şifresiz hızlı giriş (sunumda rol değiştirmek için)
api.MapPost("/demo-login", async (DemoBody b, HttpContext ctx, Db db) =>
{
    if (!demoMode) return Results.NotFound();
    var id = await db.ScalarAsync("SELECT UserID FROM dbo.Users WHERE Email = @email AND IsActive = 1",
        new { email = (b.Email ?? "").Trim().ToLowerInvariant() });
    if (id is not int uid) throw new ApiException(404, "Kullanıcı bulunamadı.");
    var user = await Auth.SessionUser(db, uid);
    await Auth.SignIn(ctx, user);
    return Results.Ok(user);
});

/* ---------- veri ve işlem uçları (giriş zorunlu) ---------- */
var secured = api.MapGroup("").RequireAuthorization();
DataEndpoints.Map(secured);
ActionEndpoints.Map(secured);

app.Run();


public record LoginBody(string? Email, string? Password);
public record DemoBody(string? Email);
public record SessionUserDto(int Id, string Email, string Name, List<string> Roles, List<int>? Care, bool Active);

public static class Auth
{
    public static int Uid(ClaimsPrincipal u) =>
        int.Parse(u.FindFirstValue(ClaimTypes.NameIdentifier) ?? throw new ApiException(401, "Oturum bulunamadı."));

    public static bool Has(ClaimsPrincipal u, params string[] roles) => roles.Any(u.IsInRole);

    public static void Require(ClaimsPrincipal u, params string[] roles)
    {
        if (!Has(u, roles)) throw new ApiException(403, "Bu işlem için yetkiniz yok.");
    }

    /// <summary>Veritabanındaki dbo.fn_YetkiliMi fonksiyonunu kullanır: yönetici veya bakım ekibi üyesi mi?</summary>
    public static async Task RequireIndividual(Db db, int uid, int individualId)
    {
        var v = await db.ScalarAsync("SELECT dbo.fn_YetkiliMi(@uid, @pid)", new { uid, pid = individualId });
        if (v is not true) throw new ApiException(403, "Bu birey için yetkiniz yok.");
    }

    public static async Task<SessionUserDto> SessionUser(Db db, int uid)
    {
        var u = await db.RowsAsync("SELECT UserID, Email, FullName, IsActive FROM dbo.Users WHERE UserID = @uid", new { uid });
        if (u.Count == 0) throw new ApiException(401, "Kullanıcı bulunamadı.");
        var roles = (await db.RowsAsync(@"
            SELECT r.RoleName FROM dbo.User_Roles ur JOIN dbo.Roles r ON r.RoleID = ur.RoleID
            WHERE ur.UserID = @uid ORDER BY r.RoleID", new { uid }))
            .Select(r => (string)r["RoleName"]!).ToList();
        List<int>? care = null;
        if (!roles.Contains("Admin"))
            care = (await db.RowsAsync("SELECT IndividualID FROM dbo.Care_Team WHERE UserID = @uid", new { uid }))
                .Select(r => (int)r["IndividualID"]!).Distinct().ToList();
        return new SessionUserDto(uid, (string)u[0]["Email"]!, (string)u[0]["FullName"]!, roles, care, u[0]["IsActive"] is not false);
    }

    public static Task SignIn(HttpContext ctx, SessionUserDto user)
    {
        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new(ClaimTypes.Name, user.Name),
            new(ClaimTypes.Email, user.Email)
        };
        claims.AddRange(user.Roles.Select(r => new Claim(ClaimTypes.Role, r)));
        var principal = new ClaimsPrincipal(new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme));
        return ctx.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, principal);
    }
}
