# Downloads Guard: scans everything that enters Downloads with Microsoft Defender.
# Never opens or runs the files. Runs hidden from the "Downloads Guard" scheduled task.
param([string]$Root = "$HOME\Downloads", [string]$Data = "$env:LOCALAPPDATA\DownloadsGuard")
$ErrorActionPreference = 'Continue'
$mutex = New-Object Threading.Mutex($false, 'Local\DownloadsGuard')
try { if (-not $mutex.WaitOne(0)) { exit 0 } } catch [Threading.AbandonedMutexException] { }

New-Item -ItemType Directory -Force $Data | Out-Null
$stateFile = "$Data\known.txt"; $log = "$Data\log.txt"
$partial = '\.(crdownload|part|partial|tmp|download|opdownload|lock)$'
$disguised = '\.(pdf|jpe?g|png|gif|docx?|xlsx?|pptx?|txt|mp4|mp3|zip|rar|7z)\s*\.(exe|scr|com|bat|cmd|ps1|js|jse|vbs|vbe|lnk|hta|msi|pif)$'

function Write-Log($m) {
  if ((Test-Path $log) -and (Get-Item $log).Length -gt 2MB) { Move-Item $log "$log.old" -Force }
  Add-Content -LiteralPath $log -Encoding UTF8 -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m"
}

# Kind is clean, warn or threat. Warnings and threats stay on screen until dismissed.
function Show-Toast($title, $body, $kind = 'warn', $path = '') {
  try {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
    $e = { param($s) [Security.SecurityElement]::Escape($s) }
    $dir = if ($path) { Split-Path $path } else { $Root }
    if (-not (Test-Path -LiteralPath $dir)) { $dir = $Root }
    $btn = "<action content='Show folder' activationType='protocol' arguments='$(& $e ([Uri]$dir).AbsoluteUri)'/>"
    if ($kind -eq 'threat') { $btn = "<action content='Protection history' activationType='protocol' arguments='windowsdefender://history'/>" }
    $stay = if ($kind -eq 'clean') { '' } else { " scenario='reminder'" }
    $sound = if ($kind -eq 'clean') { "<audio silent='true'/>" } else { "<audio src='ms-winsoundevent:Notification.Reminder'/>" }
    $img = ([Uri]"$PSScriptRoot\icons\$kind.png").AbsoluteUri
    $x = New-Object Windows.Data.Xml.Dom.XmlDocument
    $x.LoadXml("<toast$stay><visual><binding template='ToastGeneric'><image placement='appLogoOverride' src='$(& $e $img)'/><text>$(& $e $title)</text><text>$(& $e $body)</text></binding></visual><actions>$btn<action content='Dismiss' activationType='system' arguments='dismiss'/></actions>$sound</toast>")
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('DownloadsGuard').Show((New-Object Windows.UI.Notifications.ToastNotification $x))
  } catch { Write-Log "Could not show a notification: $_" }
}

# True while another program is still writing the file.
function Test-Busy($path) {
  try { $s = [IO.File]::Open($path, 'Open', 'Read', 'Read'); $s.Close(); $false }
  catch [IO.FileNotFoundException] { $false }
  catch [IO.IOException] {
    # 225 and 226 mean Defender blocked the file as a virus, so scan it now instead of waiting.
    $c = $_.Exception.GetBaseException().HResult -band 0xFFFF
    $c -ne 225 -and $c -ne 226
  }
  catch { $false }
}

# Reads the zip's file list and reports whether any entry is encrypted.
function Test-LockedZip($path) {
  try {
    $s = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
      $r = New-Object IO.BinaryReader $s
      $n = [int][Math]::Min($s.Length, 65557); [void]$s.Seek(-$n, 'End'); $b = $r.ReadBytes($n)
      for ($i = $n - 22; $i -ge 0; $i--) { if ($b[$i] -eq 0x50 -and [BitConverter]::ToUInt32($b, $i) -eq 0x06054b50) { break } }
      if ($i -lt 0) { return $false }
      $count = [BitConverter]::ToUInt16($b, $i + 10); [void]$s.Seek([BitConverter]::ToUInt32($b, $i + 16), 'Begin')
      for ($k = 0; $k -lt $count; $k++) {
        $h = $r.ReadBytes(46)
        if ($h.Length -lt 46 -or [BitConverter]::ToUInt32($h, 0) -ne 0x02014b50) { return $false }
        if ([BitConverter]::ToUInt16($h, 8) -band 1) { return $true }
        [void]$s.Seek([BitConverter]::ToUInt16($h, 28) + [BitConverter]::ToUInt16($h, 30) + [BitConverter]::ToUInt16($h, 32), 'Current')
      }
    } finally { $s.Close() }
  } catch { }
  $false
}

# Asks 7-Zip to list a rar or 7z (nothing is extracted). Returns yes, no or unknown.
function Test-LockedArchive($path) {
  $z = "$env:ProgramFiles\7-Zip\7z.exe"
  if (-not (Test-Path $z)) { return 'unknown' }
  # A dummy password stops 7-Zip from waiting for one to be typed.
  $hit = & $z l -slt -px -- $path 2>&1 | Select-String -Pattern '^Encrypted = \+|encrypted archive' | Select-Object -First 1
  if ($hit) { return 'yes' }
  & $z l -px -- $path 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) { 'no' } else { 'unknown' }
}

function Get-Files {
  $h = @{}
  Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notmatch $partial } |
    ForEach-Object { $h[$_.FullName] = "$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }
  $h
}

function Save-Known {
  $t = "$stateFile.new"
  [IO.File]::WriteAllLines($t, [string[]]@($known.GetEnumerator() | ForEach-Object { "$($_.Value)|$($_.Key)" }))
  Move-Item -LiteralPath $t $stateFile -Force
}

# Returns clean, threat or failed.
function Invoke-Scan($target) {
  $mp = 'C:\ProgramData\Microsoft\Windows Defender\Platform\CurrentVersion\MpCmdRun.exe'
  if (-not (Test-Path $mp)) { $mp = 'C:\Program Files\Windows Defender\MpCmdRun.exe' }
  $out = (& $mp -Scan -ScanType 3 -File $target) -join ' '; $code = $LASTEXITCODE
  if ($code -eq 0 -and $out -match 'found no threats') { return 'clean' }
  if ($out -match 'Threat\s+:|found [1-9]\d* threat') { return 'threat' }
  Write-Log "Scan problem (code $code): $out"
  'failed'
}

# Smallest folder that contains all of the paths.
function Get-CommonFolder($paths) {
  $d = Split-Path $paths[0]
  foreach ($p in $paths) { while (-not $p.StartsWith("$d\", 'OrdinalIgnoreCase')) { $d = Split-Path $d } }
  $d
}

# Reports files Defender's live protection caught before this script could scan them.
function Watch-Detections {
  $new = @(Get-MpThreatDetection -ErrorAction SilentlyContinue | Where-Object {
    $_.InitialDetectionTime -gt $script:lastDetect -and (($_.Resources -join ' ').IndexOf("$Root\", [StringComparison]::OrdinalIgnoreCase) -ge 0) })
  foreach ($d in $new) {
    if ($d.InitialDetectionTime -gt $script:lastDetect) { $script:lastDetect = $d.InitialDetectionTime }
    $what = ($d.Resources -join ', ')
    Write-Log "THREAT caught by Defender: $what"
    Show-Toast 'VIRUS CAUGHT in Downloads' "Defender flagged: $what. Check Windows Security > Protection history." 'threat'
  }
}

$known = @{}; $tries = @{}; $lastDetect = Get-Date
if (Test-Path $stateFile) {
  foreach ($l in [IO.File]::ReadAllLines($stateFile)) { $a = $l.Split([char[]]'|', 3); if ($a.Count -eq 3) { $known[$a[2]] = "$($a[0])|$($a[1])" } }
  Write-Log "Guard started, $($known.Count) known files."
} else {
  $known = Get-Files; Save-Known
  Write-Log "First run: $($known.Count) existing files recorded, not rescanned."
}

$w = New-Object IO.FileSystemWatcher $Root
$w.IncludeSubdirectories = $true; $w.InternalBufferSize = 65536
foreach ($e in 'Created', 'Changed', 'Renamed') { Register-ObjectEvent $w $e }
$w.EnableRaisingEvents = $true
$wait = 1
while ($true) {
  try {
    # Changes queue up even while a scan is running. The timeout is a backup in case Windows drops one.
    $ev = Wait-Event -Timeout $wait; $wait = 30
    if ($ev) { Start-Sleep -Seconds 1 }
    Get-Event | Remove-Event
    Watch-Detections
    $now = Get-Files
    $gone = @($known.Keys | Where-Object { -not $now.ContainsKey($_) })
    foreach ($k in $gone) { $known.Remove($k) }
    $new = @($now.Keys | Where-Object { $known[$_] -ne $now[$_] })
    $ready = @($new | Where-Object { -not (Test-Busy $_) })
    if ($ready.Count -lt $new.Count) { $wait = 5 }
    if (-not $ready) { if ($gone) { Save-Known }; continue }

    $flagged = @{}
    foreach ($p in $ready) {
      $name = Split-Path $p -Leaf
      $bad = $name -match $disguised
      $sealed = $name -match '\.zip$' -and (Test-LockedZip $p)
      $unread = $false
      if ($name -match '\.(rar|7z|7z\.001)$') { $a = Test-LockedArchive $p; $sealed = $a -eq 'yes'; $unread = $a -eq 'unknown' }
      if ($bad -or $sealed -or $unread) { $flagged[$p] = $true }
      if ($tries[$p]) { continue }
      if ($bad) {
        Write-Log "WARNING disguised name: $p"
        Show-Toast 'Suspicious file: do not open' "$name pretends to be a document but is a program." 'warn' $p
      }
      if ($sealed) {
        Write-Log "WARNING password-protected archive: $p"
        Show-Toast 'Locked archive: cannot be checked inside' "$name has a password. Extract it inside Downloads and its contents get scanned." 'warn' $p
      }
      if ($unread) {
        Write-Log "WARNING unreadable archive: $p"
        Show-Toast 'Archive could not be read' "$name may be damaged or have a password. Treat it as unsafe." 'warn' $p
      }
    }

    # Files are scanned one by one, except a big batch inside one subfolder, which is scanned as a folder.
    # Downloads itself is never scanned whole here: that takes minutes and would hold up the next file.
    $jobs = @(foreach ($g in ($ready | Group-Object { $_.Substring($Root.Length + 1).Split('\')[0] })) {
      $m = @($g.Group)
      if ($m.Count -gt 5) { ,@((Get-CommonFolder $m), $m) } else { foreach ($p in $m) { ,@($p, @($p)) } }
    })
    foreach ($j in $jobs) {
      $target = $j[0]; $files = $j[1]
      if (-not (Test-Path -LiteralPath $target)) { continue }
      $label = if ($files.Count -gt 1) { "$($files.Count) files in $target" } else { $target }
      $res = Invoke-Scan $target
      if ($res -eq 'failed') {
        if (-not (Test-Path -LiteralPath $target)) { continue }
        $tries[$target] = 1 + $tries[$target]
        if ($tries[$target] -lt 3) { $wait = 5; continue }
        $tries.Remove($target)
        Write-Log "NOT CHECKED, scan failed 3 times: $label"
        Show-Toast 'Download could not be scanned' "Treat as unsafe: $label" 'warn' $target
      } elseif ($res -eq 'threat') {
        $tries.Remove($target)
        Write-Log "THREAT FOUND: $label"
        Show-Toast 'VIRUS FOUND in Downloads' "$label. Do not open it." 'threat'
      } else {
        $tries.Remove($target)
        $warned = @($files | Where-Object { $flagged[$_] }).Count
        if ($warned) { Write-Log "no known threat, but $warned file(s) have a warning above: $label" } else { Write-Log "clean: $label" }
        if ($warned) { } elseif ($files.Count -gt 1 -or (Split-Path $target) -eq $Root) { Show-Toast 'No threats found' (Split-Path $label -Leaf) 'clean' $target }
      }
      foreach ($p in $files) { $known[$p] = $now[$p] }
    }
    Save-Known
  } catch { Write-Log "Error: $_"; Start-Sleep -Seconds 5 }
}
