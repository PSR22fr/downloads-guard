# Sets up Downloads Guard: icons, notification name, shortcut and the background task. Needs no admin rights.
# Safe to run again. To undo everything: setup.ps1 -Remove
param([switch]$Remove)
$task = 'Downloads Guard'
$drawer = "$HOME\Code\app-drawer\folders\Tools"
$link = Join-Path $(if (Test-Path $drawer) { $drawer } else { [Environment]::GetFolderPath('Programs') }) 'Downloads Guard.lnk'
$key = 'HKCU:\Software\Classes\AppUserModelId\DownloadsGuard'

function Stop-Guard {
  Stop-ScheduledTask $task -ErrorAction SilentlyContinue
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains("$PSScriptRoot\watch.ps1") } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
}
if ($Remove) {
  Stop-Guard
  Unregister-ScheduledTask $task -Confirm:$false -ErrorAction SilentlyContinue
  foreach ($p in $link, $key, "$env:LOCALAPPDATA\DownloadsGuard") { if (Test-Path $p) { Remove-Item $p -Recurse -Force } }
  Write-Host 'Downloads Guard was removed. You can delete this folder.'; return
}

Add-Type -AssemblyName PresentationCore, WindowsBase
$dir = "$PSScriptRoot\icons"; New-Item -ItemType Directory -Force $dir | Out-Null
$shield = 'M32,4 L56,13 V30 C56,45 46,55 32,60 C18,55 8,45 8,30 V13 Z'
$marks = @{
  clean  = '#1F9D61', 'M21,32 L29,40 L44,24'
  warn   = '#D98A00', 'M32,19 V35 M32,43.5 V44'
  threat = '#D13438', 'M23,23 L41,41 M41,23 L23,41'
}
foreach ($k in $marks.Keys) {
  $v = New-Object Windows.Media.DrawingVisual; $c = $v.RenderOpen()
  $c.PushTransform((New-Object Windows.Media.ScaleTransform 4, 4))
  $c.DrawGeometry((New-Object Windows.Media.BrushConverter).ConvertFromString($marks[$k][0]), $null, [Windows.Media.Geometry]::Parse($shield))
  $pen = New-Object Windows.Media.Pen ([Windows.Media.Brushes]::White), 5.5
  $pen.StartLineCap = $pen.EndLineCap = 'Round'; $pen.LineJoin = 'Round'
  $c.DrawGeometry($null, $pen, [Windows.Media.Geometry]::Parse($marks[$k][1])); $c.Close()
  $b = New-Object Windows.Media.Imaging.RenderTargetBitmap 256, 256, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $b.Render($v)
  $p = New-Object Windows.Media.Imaging.PngBitmapEncoder; $p.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
  $f = [IO.File]::Create("$dir\$k.png"); $p.Save($f); $f.Close()
}
# An .ico is a short header followed by the png.
$png = [IO.File]::ReadAllBytes("$dir\clean.png")
$h = [byte[]](0,0,1,0,1,0,0,0,0,0,1,0,32,0) + [BitConverter]::GetBytes([int]$png.Length) + [BitConverter]::GetBytes(22)
[IO.File]::WriteAllBytes("$dir\guard.ico", [byte[]]($h + $png))

New-Item $key -Force | Out-Null
Set-ItemProperty $key DisplayName 'Downloads Guard'
Set-ItemProperty $key IconUri "$dir\clean.png"

$l = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$l.TargetPath = "$env:WINDIR\System32\conhost.exe"
$l.Arguments = "--headless powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File `"$PSScriptRoot\ui.ps1`""
$l.IconLocation = "$dir\guard.ico"; $l.WorkingDirectory = $PSScriptRoot; $l.Save()

# Runs at sign-in, and every 5 minutes in case it was stopped. A second copy closes itself.
Stop-Guard
$act = New-ScheduledTaskAction -Execute "$env:WINDIR\System32\conhost.exe" -Argument "--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$PSScriptRoot\watch.ps1`""
$when = (New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"), (New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5))
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -StartWhenAvailable
Register-ScheduledTask $task -Action $act -Trigger $when -Settings $set -Description 'Scans everything that enters Downloads with Defender' -Force -ErrorAction Stop | Out-Null
Start-ScheduledTask $task
Write-Host "Downloads Guard is running. Open it from: $link"
