using System.Reflection;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;

namespace Orders.Api.Database;

/// <summary>
/// Лаб. 10: в Aspire базу OrdersDb створює WithCreationScript в AppHost, але в Kubernetes (aspirate, власні маніфести)
/// цього кроку немає. Тому Orders.Api сам створює базу зі скриптів db/p1 (вбудовані ресурси збірки), якщо її ще немає.
/// Вмикається налаштуванням Database:InitializeOnStartup=true; на існуючу базу не впливає.
/// </summary>
public static partial class OrdersDatabaseInitializer
{
    private static readonly string[] Scripts =
        ["schema.sql", "procedures.sql", "seed.sql", "002_confirm_order.sql", "003_integration_events.sql"];

    private const int MaxAttempts = 12;

    public static async Task InitializeAsync(WebApplication app, string connectionString, CancellationToken ct = default)
    {
        if (!app.Configuration.GetValue("Database:InitializeOnStartup", false))
            return;

        var logger = app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(OrdersDatabaseInitializer));
        var target = new SqlConnectionStringBuilder(connectionString);
        var databaseName = string.IsNullOrWhiteSpace(target.InitialCatalog) ? "CosmeticsOrdersDb" : target.InitialCatalog;
        var master = new SqlConnectionStringBuilder(connectionString) { InitialCatalog = "master" };

        for (var attempt = 1; ; attempt++)
        {
            try
            {
                await using var connection = new SqlConnection(master.ConnectionString);
                await connection.OpenAsync(ct);

                await using (var check = new SqlCommand("SELECT DB_ID(@name)", connection))
                {
                    check.Parameters.AddWithValue("@name", databaseName);
                    if (await check.ExecuteScalarAsync(ct) is not (null or DBNull))
                    {
                        logger.LogInformation("Database {Database} already exists, initialization skipped", databaseName);
                        return;
                    }
                }

                foreach (var script in Scripts)
                {
                    foreach (var batch in SplitBatches(ReadScript(script)))
                    {
                        await using var command = new SqlCommand(batch, connection) { CommandTimeout = 120 };
                        await command.ExecuteNonQueryAsync(ct);
                    }

                    logger.LogInformation("Database script {Script} applied", script);
                }

                logger.LogInformation("Database {Database} created from db/p1 scripts", databaseName);
                return;
            }
            catch (SqlException ex) when (attempt < MaxAttempts)
            {
                // У кластері под SQL Server може стартувати пізніше за orders-api
                logger.LogWarning("SQL Server is not ready ({Message}); attempt {Attempt}/{MaxAttempts}",
                    ex.Message, attempt, MaxAttempts);
                await Task.Delay(TimeSpan.FromSeconds(5), ct);
            }
        }
    }

    private static string ReadScript(string fileName)
    {
        var resourceName = $"OrdersDb.{fileName}";
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName)
            ?? throw new InvalidOperationException($"Embedded script {resourceName} not found");
        using var reader = new StreamReader(stream, detectEncodingFromByteOrderMarks: true);
        return reader.ReadToEnd();
    }

    private static IEnumerable<string> SplitBatches(string script) =>
        GoSeparator().Split(script)
            .Select(batch => batch.Trim())
            .Where(batch => batch.Length > 0);

    [GeneratedRegex(@"^\s*GO\s*;?\s*$", RegexOptions.Multiline | RegexOptions.IgnoreCase)]
    private static partial Regex GoSeparator();
}
