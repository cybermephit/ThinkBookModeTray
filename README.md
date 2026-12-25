# ThinkBook Mode Tray

ThinkBook Mode Tray shows your Lenovo Fn+Q power mode in the Windows system tray. Right-click to switch modes or set separate defaults for battery and plugged-in use. The standalone EXE and PowerShell script work without ThinkBook Toolkit.

[Download the Windows x64 EXE](https://github.com/cybermephit/ThinkBookModeTray/releases/download/v0.4/ThinkBookModeTray.exe) · [Release notes](https://github.com/cybermephit/ThinkBookModeTray/releases/tag/v0.4)

## Getting started

Save the unsigned EXE in a permanent folder and run it. If upgrading, exit the old script and remove its Start.vbs shortcut from shell:startup first. Right-click the tray icon to enable **Start with Windows**, select a mode or change either default. Disable startup before moving or deleting the file.

| Icon | Lenovo mode |
| --- | --- |
| Q | Quiet / Power saving |
| B | Balanced / Intelligent |
| P | Performance |
| G | Geek |
| ? | Unavailable or unknown |

The initial defaults are Quiet on battery and Balanced on AC. The app applies them on startup and power-source changes. Manual choices last until the next source change or restart. Changing the active default applies it immediately.

## How it works

The Go launcher extracts the embedded ModeTray.ps1 into a temporary directory, runs Windows PowerShell in the background and removes the directory on normal exit. The script can also run directly without the EXE startup toggle. Registry notifications and Windows power broadcasts drive updates.

Switching requires LenovoProcessManagement dispatcher version 8192 or later and permission to send service commands. Older LITSSVC installations support detection only. The icon shows Lenovo's reported state. Some modes may be unavailable on battery or on other models.

Defaults are stored in %LOCALAPPDATA%\ThinkBookModeTray\config.json and mirrored to HKCU\Software\ThinkBookModeTray. Autostart uses the current user's Run key.

## Build with Go

From the repository directory in PowerShell, run

```powershell
$env:GOOS = 'windows'
$env:GOARCH = 'amd64'
go build -ldflags="-H windowsgui -s -w" -o ThinkBookModeTray.exe main.go
```

The mode mappings and service commands are based on [ThinkBook Toolkit](https://github.com/lhzlhz419/ThinkBookToolkit), particularly ItsModeDetector.cs and ItsModeController.cs. This is an independent utility.

## ThinkBook Toolkit users

An optional [Toolkit plugin](plugin/) adds a separate tray icon and source defaults. The standalone EXE does not require Toolkit.
