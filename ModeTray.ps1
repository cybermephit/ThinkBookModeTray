param([switch]$Probe)
$ErrorActionPreference = 'Stop'
function Read-Mode {
    $modern = 'HKLM:\SYSTEM\CurrentControlSet\Services\LenovoProcessManagement\Performance\PowerSlider'
    $legacy = 'HKLM:\SYSTEM\CurrentControlSet\Services\LITSSVC\LNBITS\IC\MMC'
    $m = Get-ItemProperty -LiteralPath $modern -ErrorAction SilentlyContinue
    if ($null -ne $m -and $m.Version -ge 8192) {
        $field = if (($m.ITS_FN_Capability -band 16) -ne 0) {'ITS_CurrentSettingV'} else {'ITS_CurrentSetting'}
        $v = $m.$field
        if ($null -ne $v) { switch ([int]$v) { 0 {return 'Balanced'} 1 {return 'Quiet'} 3 {return 'Performance'} 4 {return 'Geek'} } }
        return 'Unknown'
    }
    $l = Get-ItemProperty -LiteralPath $legacy -ErrorAction SilentlyContinue
    if ($null -ne $l) { switch ("$($l.AutomaticModeSetting),$($l.CurrentSetting)") { '2,0' {return 'Balanced'} '1,1' {return 'Quiet'} '1,3' {return 'Performance'} '1,4' {return 'Geek'} } }
    return 'Unknown'
}
if ($Probe) { Read-Mode; return }
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing,System -TypeDefinition @'
using System; using System.Runtime.InteropServices;
using System.Threading; using Microsoft.Win32; using System.Windows.Forms;
public sealed class TrayEvents : NativeWindow, IDisposable {
    public event EventHandler Changed;
    private readonly ManualResetEvent stop = new ManualResetEvent(false);
    private readonly Thread[] workers;
    private int queued;
    private volatile bool disposed;
    private const int WM_REFRESH = 0x8001;
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("advapi32.dll")] private static extern int RegNotifyChangeKeyValue(Microsoft.Win32.SafeHandles.SafeRegistryHandle h, bool subtree, uint filter, Microsoft.Win32.SafeHandles.SafeWaitHandle evt, bool async);
    private readonly IntPtr hwnd;
    public TrayEvents() {
        CreateHandle(new CreateParams()); hwnd = Handle;
        string[] paths = { @"SYSTEM\CurrentControlSet\Services\LenovoProcessManagement\Performance\PowerSlider", @"SYSTEM\CurrentControlSet\Services\LITSSVC\LNBITS\IC\MMC" };
        workers = new Thread[paths.Length];
        for(int i=0;i<paths.Length;i++) { string path=paths[i]; workers[i]=new Thread(delegate(){Watch(path);}); workers[i].IsBackground=true; workers[i].Start(); }
    }
    private void Signal() { if (!disposed && Interlocked.Exchange(ref queued,1)==0) { if(!PostMessage(hwnd,WM_REFRESH,IntPtr.Zero,IntPtr.Zero)) Interlocked.Exchange(ref queued,0); } }
    private void Watch(string path) {
        while(!stop.WaitOne(0)) {
            try {
                // Watch the nearest existing ancestor if the target is missing.
                string candidate=path; RegistryKey key=null;
                while(key==null) { key=Registry.LocalMachine.OpenSubKey(candidate,false); if(key==null) { int cut=candidate.LastIndexOf('\\'); if(cut<0) break; candidate=candidate.Substring(0,cut); } }
                if(key==null) throw new InvalidOperationException();
                using(key) using(AutoResetEvent evt=new AutoResetEvent(false)) {
                    int rc=RegNotifyChangeKeyValue(key.Handle,true,5,evt.SafeWaitHandle,true);
                    if(rc!=0) throw new InvalidOperationException("Registry notification: "+rc);
                    Signal();
                    if(WaitHandle.WaitAny(new WaitHandle[]{stop,evt})==0) return;
                }
            } catch { if(stop.WaitOne(5000)) return; }
        }
    }
    protected override void WndProc(ref Message m) {
        if(m.Msg==WM_REFRESH) { Interlocked.Exchange(ref queued,0); if(!disposed && Changed!=null) Changed(this,EventArgs.Empty); }
        // Broadcast power status change and resume notifications.
        if(m.Msg==0x218) { long code=m.WParam.ToInt64(); if(code==10 || code==7 || code==18 || code==6) Signal(); }
        base.WndProc(ref m);
    }
    public void Dispose() { disposed=true; stop.Set(); foreach(Thread t in workers) t.Join(); DestroyHandle(); stop.Dispose(); }
}
public static class TrayNative { [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h); }
'@
$mutex = New-Object System.Threading.Mutex($false, 'Local\ThinkBookModeTray')
if (-not $mutex.WaitOne(0)) { $mutex.Dispose(); return }
$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$script:configPath = Join-Path $env:LOCALAPPDATA 'ThinkBookModeTray\config.json'
$script:regPath = 'HKCU:\Software\ThinkBookModeTray'
$script:modes = @('Quiet','Balanced','Performance','Geek')
$script:defaults = @{Battery='Quiet';AC='Balanced'}
$script:lastSource = ''
$script:pending = $null
$script:notice = ''
function Save-Defaults {
    New-Item -ItemType Directory -Path (Split-Path $script:configPath) -Force | Out-Null
    $script:defaults | ConvertTo-Json | Set-Content -LiteralPath $script:configPath -Encoding UTF8
    New-Item -Path $script:regPath -Force | Out-Null
    foreach ($k in @('Battery','AC')) { New-ItemProperty -Path $script:regPath -Name $k -Value $script:defaults[$k] -PropertyType String -Force | Out-Null }
}
try {
    $saved = if (Test-Path $script:configPath) { Get-Content -LiteralPath $script:configPath -Raw | ConvertFrom-Json } else { Get-ItemProperty -Path $script:regPath -ErrorAction SilentlyContinue }
    foreach ($k in @('Battery','AC')) { if ($script:modes -contains $saved.$k) { $script:defaults[$k] = $saved.$k } }
    Save-Defaults
} catch { $script:notice = 'Config save failed: ' + $_.Exception.Message }
function Get-Source {
    switch ([System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus.ToString()) { 'Online' { 'AC' } 'Offline' { 'Battery' } default { 'Unknown' } }
}
function Set-Mode([string]$mode) {
    try {
        $script:pending = $null
        $confirmation.Stop()
        if ((Read-Mode) -eq $mode) { $script:notice = ''; return }
        $m = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\LenovoProcessManagement\Performance\PowerSlider'
        if ($m.Version -lt 8192) { throw 'Modern Lenovo dispatcher not available; switching disabled.' }
        $command = @{Balanced=163;Quiet=164;Performance=165;Geek=172}[$mode]
        if ($null -eq $command) { throw 'Invalid mode' }
        $svc = New-Object System.ServiceProcess.ServiceController('LenovoProcessManagement')
        try { $svc.ExecuteCommand([int]$command) } finally { $svc.Dispose() }
        $script:pending = @{Mode=$mode;Until=[DateTime]::UtcNow.AddSeconds(12)}
        $script:notice = "Requested $mode; waiting for confirmation"
        $confirmation.Start()
    } catch { $script:notice = 'Switch failed: ' + $_.Exception.Message; $tray.ShowBalloonTip(5000,'ThinkBook Mode Tray',$script:notice,[System.Windows.Forms.ToolTipIcon]::Warning) }
}
Add-Type -AssemblyName System.ServiceProcess
$power = $menu.Items.Add('Power source: Unknown'); $power.Enabled = $false
$currentMenu = $menu.Items.Add('Switch current mode')
$batteryMenu = $menu.Items.Add('Battery default')
$acMenu = $menu.Items.Add('Plugged-in default')
$noticeItem = $menu.Items.Add(''); $noticeItem.Enabled = $false
foreach ($parent in @($currentMenu,$batteryMenu,$acMenu)) {
    foreach ($mode in $script:modes) {
        $item = $parent.DropDownItems.Add($mode)
        $item.Tag = $parent.Text
        $item.Add_Click({ param($sender,$eventArgs)
            if ($sender.Tag -eq 'Switch current mode') { Set-Mode $sender.Text }
            else {
                $key = if ($sender.Tag -eq 'Battery default') {'Battery'} else {'AC'}
                $script:defaults[$key] = $sender.Text
                try { Save-Defaults; $script:notice = ''; if ((Get-Source) -eq $key) { Set-Mode $sender.Text } } catch { $script:notice = 'Config save failed: ' + $_.Exception.Message }
            }
            Update-Tray
        })
    }
}
$startup = $menu.Items.Add('Start with Windows')
$runPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$exe = $env:THINKBOOK_TRAY_EXE
$startup.Enabled = [bool]$exe
function Update-Startup {
    $entry = Get-ItemProperty -LiteralPath $runPath -Name ThinkBookModeTray -ErrorAction SilentlyContinue
    $startup.Checked = [bool]($entry -and $entry.ThinkBookModeTray -eq ('"' + $exe + '"'))
}
$startup.Add_Click({
    try {
        if ($startup.Checked) { Remove-ItemProperty -LiteralPath $runPath -Name ThinkBookModeTray -ErrorAction Stop }
        else { New-Item -Path $runPath -Force | Out-Null; New-ItemProperty -LiteralPath $runPath -Name ThinkBookModeTray -Value ('"' + $exe + '"') -PropertyType String -Force | Out-Null }
        Update-Startup
    } catch { $tray.ShowBalloonTip(5000,'ThinkBook Mode Tray', $_.Exception.Message,[System.Windows.Forms.ToolTipIcon]::Warning) }
})
Update-Startup
$refresh = $menu.Items.Add('Refresh')
$exit = $menu.Items.Add('Exit')
$tray.ContextMenuStrip = $menu
$script:last = ''
function Update-Tray {
    try { $mode = Read-Mode } catch { $mode = 'Unknown' }
    $source = Get-Source
    if ($source -ne 'Unknown' -and $source -ne $script:lastSource) {
        $script:lastSource = $source
        Set-Mode $script:defaults[$source]
    }
    if ($script:pending) {
        if ($mode -eq $script:pending.Mode) { $script:pending = $null; $confirmation.Stop(); $script:notice = '' }
        elseif ([DateTime]::UtcNow -ge $script:pending.Until) { $script:notice = 'Requested mode was not confirmed'; $script:pending = $null; $confirmation.Stop() }
    }
    $power.Text = if ($source -eq 'AC') {'Power source: Plugged in'} elseif ($source -eq 'Battery') {'Power source: Battery'} else {'Power source: Unknown'}
    $batteryMenu.Text = "Battery default: $($script:defaults.Battery)"
    $acMenu.Text = "Plugged-in default: $($script:defaults.AC)"
    foreach ($i in $currentMenu.DropDownItems) { $i.Checked = $i.Text -eq $mode }
    foreach ($i in $batteryMenu.DropDownItems) { $i.Checked = $i.Text -eq $script:defaults.Battery }
    foreach ($i in $acMenu.DropDownItems) { $i.Checked = $i.Text -eq $script:defaults.AC }
    $noticeItem.Text = $script:notice; $noticeItem.Visible = [bool]$script:notice
    if ($mode -eq $script:last) { return }
    $letter = @{Quiet='Q';Balanced='B';Performance='P';Geek='G';Unknown='?'}[$mode]
    $color = @{Quiet='#16803c';Balanced='#245dc1';Performance='#c62828';Geek='#7935ad';Unknown='#666666'}[$mode]
    $bmp = New-Object System.Drawing.Bitmap(32,32)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $font = New-Object System.Drawing.Font('Segoe UI',20,[System.Drawing.FontStyle]::Bold,[System.Drawing.GraphicsUnit]::Pixel)
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.Clear([System.Drawing.ColorTranslator]::FromHtml($color))
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.DrawString($letter,$font,[System.Drawing.Brushes]::White,(New-Object System.Drawing.RectangleF(0,0,32,32)),$fmt)
    $h = $bmp.GetHicon(); $borrowed = [System.Drawing.Icon]::FromHandle($h); $icon = $borrowed.Clone(); $borrowed.Dispose(); [void][TrayNative]::DestroyIcon($h)
    $old = $tray.Icon; $tray.Icon = $icon; if ($old) {$old.Dispose()}
    $fmt.Dispose(); $font.Dispose(); $g.Dispose(); $bmp.Dispose()
    $tray.Text = "ThinkBook: $mode"; $script:last = $mode
}
$confirmation = New-Object System.Windows.Forms.Timer
$confirmation.Interval = 12200
$confirmation.Add_Tick({ $confirmation.Stop(); Update-Tray })
$refresh.Add_Click({Update-Tray})
$menu.Add_Opening({Update-Startup; Update-Tray})
$exit.Add_Click({[System.Windows.Forms.Application]::ExitThread()})
$events = $null
try {
    $events = New-Object TrayEvents
    $events.Add_Changed({Update-Tray})
    Update-Tray; $tray.Visible = $true
    [System.Windows.Forms.Application]::Run()
}
finally {
    if ($events) { $events.Dispose() }
    $confirmation.Stop(); $confirmation.Dispose()
    $tray.Visible = $false; if ($tray.Icon) {$tray.Icon.Dispose()}
    $tray.Dispose(); $menu.Dispose(); $mutex.ReleaseMutex(); $mutex.Dispose()
}
