using Microsoft.Data.SqlClient;
using Microsoft.Win32;

namespace OgksApi;

/// <summary>
/// Veritabanı bağlantısını otomatik bulur. appsettings.json içinde bağlantı "auto" ise
/// (veya yazılan bağlantı çalışmazsa) bu bilgisayardaki SQL Server kurulumlarını sırayla dener
/// ve içinde OGKS_DB veritabanı olan ilkini kullanır. Windows kimlik doğrulaması kullanılır.
/// </summary>
public static class ConnectionFinder
{
    const string Template = "Server={0};Database=OGKS_DB;Trusted_Connection=True;TrustServerCertificate=True;";

    public static async Task<string> FindAsync(string configured)
    {
        var candidates = new List<string>();
        if (!string.IsNullOrWhiteSpace(configured) && !configured.Trim().Equals("auto", StringComparison.OrdinalIgnoreCase))
            candidates.Add(configured);

        var servers = new List<string> { "localhost" };
        if (OperatingSystem.IsWindows())
        {
            // Kurulu SQL Server örnekleri kayıt defterinde listelenir (MSSQLSERVER = varsayılan örnek)
            foreach (var view in new[] { RegistryView.Registry64, RegistryView.Registry32 })
            {
                using var hklm = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view);
                using var key = hklm.OpenSubKey(@"SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL");
                if (key == null) continue;
                foreach (var name in key.GetValueNames())
                    servers.Add(name.Equals("MSSQLSERVER", StringComparison.OrdinalIgnoreCase) ? "localhost" : @"localhost\" + name);
            }
        }
        servers.Add(@"localhost\SQLEXPRESS");
        servers.Add(@"(localdb)\MSSQLLocalDB");
        candidates.AddRange(servers.Distinct(StringComparer.OrdinalIgnoreCase).Select(s => string.Format(Template, s)));

        var tried = new List<string>();
        foreach (var cs in candidates.Distinct())
        {
            var server = ServerOf(cs);
            tried.Add(server);
            try
            {
                await using var c = new SqlConnection(cs + "Connect Timeout=3;");
                await c.OpenAsync();
                using var cmd = new SqlCommand("SELECT COUNT(*) FROM dbo.Users", c);
                await cmd.ExecuteScalarAsync();
                Console.ForegroundColor = ConsoleColor.Green;
                Console.WriteLine($"Veritabanına bağlanıldı: {server} / OGKS_DB");
                Console.ResetColor();
                return cs;
            }
            catch
            {
                // bu sunucuda OGKS_DB yok veya erişilemiyor, sıradakini dene
            }
        }

        throw new InvalidOperationException(
            "OGKS_DB veritabanı bulunamadı. Denenen sunucular: " + string.Join(", ", tried) +
            ". SQL Server'ın çalıştığından ve SQL dosyalarının çalıştırıldığından emin olun; gerekirse " +
            "appsettings.json içindeki ConnectionStrings:Ogks satırına SSMS'teki sunucu adını yazın.");
    }

    static string ServerOf(string cs)
    {
        foreach (var part in cs.Split(';'))
        {
            var kv = part.Split('=', 2);
            if (kv.Length == 2 && kv[0].Trim().Equals("Server", StringComparison.OrdinalIgnoreCase)) return kv[1].Trim();
        }
        return "?";
    }
}
