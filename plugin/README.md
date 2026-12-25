# ThinkBook Mode Tray for Toolkit

This plugin adds a separate tray icon showing the current Lenovo power mode while ThinkBook Toolkit is running. Right-click to switch modes, or use the plugin settings to choose defaults for battery and plugged-in use.

[Download plugin ZIP](https://github.com/cybermephit/ThinkBookModeTray/raw/refs/heads/main/dist/ThinkBookModeTray.Plugin.zip) · [Windows build](https://github.com/cybermephit/ThinkBookModeTray/actions/runs/51814586598)

Experimental, Windows x64, ThinkBook Toolkit plugin API v2. The standalone EXE remains independent. Use one source of power-mode automation at a time.

Import the plugin ZIP on the Plugins page, restart and review permissions before enabling. The plugin reads the Toolkit snapshot and sends mode changes via host.control. Right-click the separate letter icon to switch modes. Q means power saving, B intelligent, P performance, G Geek, S quiet performance and ? unavailable. The Toolkit refresh cadence determines latency.

Under **Mode tray**, choose a battery default and a plugged-in default. Both begin at **Unchanged**. A configured mode applies on the first known power source, on a source transition or when changing the active default. Manual changes persist between those events. Disable the plugin in Toolkit to remove its icon.

## Build

With .NET SDK 9, run from the project root and replace the example Toolkit source directory.

```powershell
dotnet build plugin/ModeTray.csproj -c Release -p:ToolkitRoot=C:/src/ThinkBookToolkit -o output
Compress-Archive -Path output/ModeTray.dll,plugin/plugin.json -DestinationPath ThinkBookModeTray.Plugin.zip
```

The [Windows build](https://github.com/cybermephit/ThinkBookModeTray/actions/workflows/plugin.yml) produces the same two-file package. Test on hardware with Fn+Q, AC transitions, sleep/resume, Explorer restart and plugin disable before relying on automation.
