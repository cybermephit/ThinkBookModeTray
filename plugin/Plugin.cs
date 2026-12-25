using System.Text.Json;
using ThinkBookToolkit.PluginApi;

namespace ModeTray;

public sealed class Plugin : IToolkitPlugin
{
    private readonly Tray tray = new();
    private bool? lastAc;
    private string? lastDefault;
    private static readonly string[] Modes = ["Unknown", "PowerSaving", "Intelligent", "Performance", "Geek", "QuietPerformance"];

    public ValueTask<PluginResult> EvaluateAsync(PluginRequest request, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        var data = request.Context.Data;
        if (!data.TryGetProperty("Snapshot", out var state))
            return ValueTask.FromResult(new PluginResult(new Dictionary<string, double?>()));

        var mode = state.GetProperty("PerformanceMode").GetInt32();
        if (mode < 0 || mode >= Modes.Length) mode = 0;
        bool? ac = state.TryGetProperty("Battery", out var battery) && battery.ValueKind == JsonValueKind.Object &&
            battery.TryGetProperty("IsAcConnected", out var power) && power.ValueKind is JsonValueKind.True or JsonValueKind.False
            ? power.GetBoolean() : null;
        tray.Update(mode, ac, request.CommandResults.LastOrDefault()?.Status);
        int target = tray.TakeSelection();
        if (ac.HasValue)
        {
            var setting = request.PluginSettings[ac.Value ? "ac" : "battery"].GetString();
            if (ac != lastAc || setting != lastDefault)
            {
                target = setting switch { "Quiet" => 1, "Balanced" => 2, "Performance" => 3, "Geek" => 4, _ => target };
                lastAc = ac;
                lastDefault = setting;
            }
        }
        HostCommand[] commands = target is >= 1 and <= 4 && target != mode
            ? [new HostCommand("toolkit.performance.mode.set", new Dictionary<string, JsonElement>
              { ["mode"] = JsonSerializer.SerializeToElement(Modes[target]) }) { RequestId = Guid.NewGuid().ToString("N") }]
            : [];
        return ValueTask.FromResult(new PluginResult(new Dictionary<string, double?>(), Commands: commands));
    }

    public ValueTask DisposeAsync()
    {
        tray.Dispose();
        return ValueTask.CompletedTask;
    }
}
