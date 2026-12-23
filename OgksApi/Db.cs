using System.Data;
using Microsoft.Data.SqlClient;

namespace OgksApi;

/// <summary>Kullanıcıya gösterilecek, anlaşılır hata (HTTP durum kodu + Türkçe mesaj).</summary>
public class ApiException : Exception
{
    public int Status { get; }
    public ApiException(int status, string message) : base(message) { Status = status; }
}

/// <summary>
/// SQL Server erişim yardımcısı. Tüm sorgular parametrelidir (SQL injection'a kapalı).
/// Parametreler anonim nesneyle verilir: new { uid = 3, pid = 2 }  ->  @uid, @pid
/// </summary>
public class Db
{
    private readonly string _cs;
    public Db(string connectionString) { _cs = connectionString; }

    public async Task<SqlConnection> OpenAsync()
    {
        var c = new SqlConnection(_cs);
        await c.OpenAsync();
        return c;
    }

    private static void AddParams(SqlCommand cmd, object? prm)
    {
        if (prm == null) return;
        foreach (var p in prm.GetType().GetProperties())
            cmd.Parameters.AddWithValue("@" + p.Name, p.GetValue(prm) ?? DBNull.Value);
    }

    private static async Task<List<Dictionary<string, object?>>> ReadAll(SqlDataReader r)
    {
        var list = new List<Dictionary<string, object?>>();
        while (await r.ReadAsync())
        {
            var row = new Dictionary<string, object?>();
            for (int i = 0; i < r.FieldCount; i++)
                row[r.GetName(i)] = r.IsDBNull(i) ? null : r.GetValue(i);
            list.Add(row);
        }
        return list;
    }

    /// <summary>SELECT sonucu: her satır bir sözlük (sütun adı -> değer). JSON'a doğrudan çevrilir.</summary>
    public async Task<List<Dictionary<string, object?>>> RowsAsync(string sql, object? prm = null,
        SqlConnection? conn = null, SqlTransaction? tx = null)
    {
        var own = conn == null;
        var c = conn ?? await OpenAsync();
        try
        {
            using var cmd = new SqlCommand(sql, c, tx);
            AddParams(cmd, prm);
            using var r = await cmd.ExecuteReaderAsync();
            return await ReadAll(r);
        }
        finally { if (own) await c.DisposeAsync(); }
    }

    public async Task<object?> ScalarAsync(string sql, object? prm = null,
        SqlConnection? conn = null, SqlTransaction? tx = null)
    {
        var own = conn == null;
        var c = conn ?? await OpenAsync();
        try
        {
            using var cmd = new SqlCommand(sql, c, tx);
            AddParams(cmd, prm);
            var v = await cmd.ExecuteScalarAsync();
            return v is DBNull ? null : v;
        }
        finally { if (own) await c.DisposeAsync(); }
    }

    /// <summary>INSERT / UPDATE / DELETE: etkilenen satır sayısını döner.</summary>
    public async Task<int> ExecAsync(string sql, object? prm = null,
        SqlConnection? conn = null, SqlTransaction? tx = null)
    {
        var own = conn == null;
        var c = conn ?? await OpenAsync();
        try
        {
            using var cmd = new SqlCommand(sql, c, tx);
            AddParams(cmd, prm);
            return await cmd.ExecuteNonQueryAsync();
        }
        finally { if (own) await c.DisposeAsync(); }
    }

    /// <summary>Stored procedure çağırır. outputParam verilirse o INT çıkış parametresinin değerini döner.</summary>
    public async Task<int?> ProcAsync(string name, object? prm = null, string? outputParam = null)
    {
        await using var c = await OpenAsync();
        using var cmd = new SqlCommand(name, c) { CommandType = CommandType.StoredProcedure };
        AddParams(cmd, prm);
        SqlParameter? output = null;
        if (outputParam != null)
        {
            output = new SqlParameter("@" + outputParam, SqlDbType.Int) { Direction = ParameterDirection.Output };
            cmd.Parameters.Add(output);
        }
        await cmd.ExecuteNonQueryAsync();
        return output?.Value is int id ? id : null;
    }

    /// <summary>Birden fazla komutu tek transaction içinde çalıştırır; hata olursa hepsi geri alınır.</summary>
    public async Task TxAsync(Func<SqlConnection, SqlTransaction, Task> work)
    {
        await using var c = await OpenAsync();
        using var tx = c.BeginTransaction();
        try
        {
            await work(c, tx);
            tx.Commit();
        }
        catch
        {
            try { tx.Rollback(); } catch { /* bağlantı kapanmış olabilir */ }
            throw;
        }
    }
}
