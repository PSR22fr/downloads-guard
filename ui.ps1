# Downloads Guard window: status, history and controls. Nothing here opens a downloaded file.
param([string]$Shot, [switch]$Dark)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$root = "$HOME\Downloads"; $log = "$env:LOCALAPPDATA\DownloadsGuard\log.txt"; $task = 'Downloads Guard'
$light = (Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize -ErrorAction SilentlyContinue).AppsUseLightTheme -ne 0 -and -not $Dark
$c = if ($light) { @{ BG='#F4F6F5'; CARD='#FFFFFF'; TEXT='#17211C'; SUB='#5C6963'; LINE='#DFE5E2'; HOVER='#EAEFEC'; GOOD='#17794A'; WARN='#955E00'; BAD='#B3262B' } }
     else { @{ BG='#151A18'; CARD='#1E2522'; TEXT='#EDF2EF'; SUB='#9DABA4'; LINE='#303A35'; HOVER='#2A332F'; GOOD='#5CCB94'; WARN='#F0B44C'; BAD='#FF8589' } }
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  Title="Downloads Guard" Width="720" Height="640" MinWidth="560" MinHeight="420" WindowStartupLocation="CenterScreen"
  Background="{BG}" Foreground="{TEXT}" FontFamily="Segoe UI" FontSize="14" UseLayoutRounding="True">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{TEXT}"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{CARD}" BorderBrush="{LINE}" BorderThickness="1" CornerRadius="6" Padding="14,7">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{HOVER}"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{GOOD}"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.5"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="10"/><Setter Property="MinWidth" Value="10"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
          <Border Background="{SUB}" Opacity="0.5" CornerRadius="3" Margin="2,2,3,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="ToolTip" Value="{Binding Path}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="b" Background="Transparent" BorderBrush="{LINE}" BorderThickness="0,0,0,1" Padding="16,10"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{HOVER}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="{HOVER}"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <DockPanel Margin="24">
    <DockPanel DockPanel.Dock="Top" Margin="0,0,0,18">
      <Image x:Name="Icon" Width="56" Height="56" Margin="0,0,16,0"/>
      <Button x:Name="Power" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="12,0,0,0"/>
      <StackPanel VerticalAlignment="Center">
        <TextBlock x:Name="Status" FontSize="22" FontWeight="SemiBold"/>
        <TextBlock x:Name="Detail" Foreground="{SUB}" TextWrapping="Wrap" Margin="0,2,0,0"/>
      </StackPanel>
    </DockPanel>
    <WrapPanel DockPanel.Dock="Top" Margin="0,0,0,18">
      <Button x:Name="ScanAll" Content="Scan all of Downloads"/>
      <Button x:Name="OpenDir" Content="Open Downloads"/>
      <Button x:Name="History" Content="Protection history"/>
    </WrapPanel>
    <DockPanel DockPanel.Dock="Top" Margin="0,0,0,8">
      <CheckBox x:Name="Problems" DockPanel.Dock="Right" Content="Problems only" Foreground="{TEXT}" VerticalContentAlignment="Center"/>
      <TextBlock x:Name="Heading" FontWeight="SemiBold"/>
    </DockPanel>
    <TextBlock DockPanel.Dock="Bottom" Foreground="{SUB}" FontSize="12" Margin="0,10,0,0" Text="Double-click a file to see it in its folder. It won't be opened."/>
    <Border Background="{CARD}" BorderBrush="{LINE}" BorderThickness="1" CornerRadius="8">
      <Grid>
        <TextBlock x:Name="Empty" Foreground="{SUB}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        <ListBox x:Name="List" Foreground="{TEXT}" Background="Transparent" BorderThickness="0" ScrollViewer.HorizontalScrollBarVisibility="Disabled" Margin="0,4">
          <ListBox.ItemTemplate><DataTemplate>
            <DockPanel>
              <TextBlock DockPanel.Dock="Right" Text="{Binding When}" Foreground="{SUB}" FontSize="12" VerticalAlignment="Center" Margin="12,0,0,0"/>
              <TextBlock Text="{Binding Label}" Foreground="{Binding Color}" FontWeight="SemiBold" Width="112" VerticalAlignment="Center"/>
              <StackPanel>
                <TextBlock Text="{Binding Name}" TextTrimming="CharacterEllipsis"/>
                <TextBlock Text="{Binding Note}" Foreground="{SUB}" FontSize="12" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </DockPanel>
          </DataTemplate></ListBox.ItemTemplate>
        </ListBox>
      </Grid>
    </Border>
  </DockPanel>
</Window>
'@
foreach ($k in $c.Keys) { $xaml = $xaml.Replace("{$k}", $c[$k]) }
$win = [Windows.Markup.XamlReader]::Parse($xaml)
$u = @{}; foreach ($n in 'Icon','Power','Status','Detail','ScanAll','OpenDir','History','Problems','Heading','Empty','List') { $u[$n] = $win.FindName($n) }
$win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$PSScriptRoot\icons\clean.png")

$kinds = @(
  @('^clean: (.+)$', 'Clean', 'GOOD', 'No threats found'),
  @('^FULL SCAN clean: (.+)$', 'Clean', 'GOOD', 'Full scan, no threats found'),
  @('^FULL SCAN found a threat: (.+)$', 'Virus', 'BAD', 'Full scan found a threat. See Protection history'),
  @('^FULL SCAN did not finish: (.+)$', 'Not checked', 'WARN', 'The full scan did not finish'),
  @('^WARNING disguised name: (.+)$', 'Suspicious', 'WARN', 'A program pretending to be a document. Do not open it'),
  @('^WARNING password-protected \w+: (.+)$', 'Locked', 'WARN', 'Has a password, so its contents were not checked'),
  @('^WARNING unreadable archive: (.+)$', 'Unreadable', 'WARN', 'Damaged or locked, so its contents were not checked'),
  @('^NOT CHECKED, .*?: (.+)$', 'Not checked', 'WARN', 'The scan failed. Treat it as unsafe'),
  @('^THREAT FOUND: (.+)$', 'Virus', 'BAD', 'Threat found. Do not open it'),
  @('^THREAT caught by Defender: (.+)$', 'Virus', 'BAD', 'Caught by Defender. See Protection history'))

function Read-Events {
  if (-not (Test-Path $log)) { return }
  $s = New-Object IO.StreamReader ([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite, Delete'))
  try { $lines = $s.ReadToEnd() -split "`r?`n" } finally { $s.Close() }
  $lines = @($lines | Select-Object -Last 1000); [array]::Reverse($lines); $n = 0
  foreach ($l in $lines) {
    if ($l.Length -lt 22) { continue }
    $m = $l.Substring(21)
    foreach ($k in $kinds) {
      if ($m -notmatch $k[0]) { continue }
      $path = $Matches[1] -replace '^\w+:_', ''; $many = ''
      if ($path -match '^(\d+ files) in (.+)$') { $many = "$($Matches[1]) in "; $path = $Matches[2] }
      if ($u.Problems.IsChecked -and $k[2] -eq 'GOOD') { break }
      $t = [datetime]::ParseExact($l.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $null)
      $when = if ($t.Date -eq (Get-Date).Date) { $t.ToString('h:mm tt') } else { $t.ToString('d MMM, h:mm tt') }
      [pscustomobject]@{ When = $when; Label = $k[1]; Color = $c[$k[2]]; Name = $many + (Split-Path $path -Leaf); Note = $k[3]; Path = $path }
      $n++; break
    }
    if ($n -ge 300) { break }
  }
}

# The guard holds this lock for as long as it is running.
function Test-Guard { $m = $null; $ok = [Threading.Mutex]::TryOpenExisting('Local\DownloadsGuard', [ref]$m); if ($m) { $m.Dispose() }; $ok }

$st = @{ stamp = $null; scan = $null; rt = $null }
function Update-Status {
  $on = Test-Guard
  $kind = 'clean'
  if ($st.scan) { $u.Status.Text = 'Scanning all of Downloads'; $u.Detail.Text = "Started $($st.began.ToString('h:mm tt')). You can keep using the PC." }
  elseif (-not $on) { $kind = 'threat'; $u.Status.Text = 'Guard is off'; $u.Detail.Text = 'New downloads get no checks or warnings from the guard.' }
  elseif ($st.rt -eq $false) { $kind = 'threat'; $u.Status.Text = 'Defender is off'; $u.Detail.Text = 'Turn on real-time protection in Windows Security.' }
  else { $u.Status.Text = 'Downloads is protected'; $u.Detail.Text = 'Every new file is scanned when it arrives.' }
  $u.Power.Content = if ($on) { 'Turn off' } else { 'Turn on' }
  if ($st.icon -ne $kind) { $st.icon = $kind; $u.Icon.Source = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$PSScriptRoot\icons\$kind.png") }
}
function Update-List([switch]$Force) {
  $f = Get-Item $log -ErrorAction SilentlyContinue; $stamp = "$($f.Length)"
  if (-not $Force -and $stamp -eq $st.stamp) { return }
  $st.stamp = $stamp
  $items = @(Read-Events); $u.List.ItemsSource = $items
  $u.Heading.Text = if ($u.Problems.IsChecked) { "Problems ($($items.Count))" } else { 'Recent files' }
  $u.Empty.Text = if ($items.Count) { '' } elseif ($u.Problems.IsChecked) { 'No problems found.' } else { 'New downloads will show up here.' }
}

$u.Problems.Add_Click({ Update-List -Force })
$u.OpenDir.Add_Click({ Start-Process explorer.exe "`"$root`"" })
$u.History.Add_Click({ Start-Process 'windowsdefender://history' })
$u.List.Add_MouseDoubleClick({
  $i = $u.List.SelectedItem; if (-not $i) { return }
  if (Test-Path -LiteralPath $i.Path) { Start-Process explorer.exe "/select,`"$($i.Path)`"" } else { $u.Detail.Text = "$($i.Name) is no longer there."; $st.hold = (Get-Date).AddSeconds(4) }
})
$u.Power.Add_Click({
  try {
    if (Test-Guard) {
      Disable-ScheduledTask $task -ErrorAction Stop | Out-Null; Stop-ScheduledTask $task
      Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains("$PSScriptRoot\watch.ps1") } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    } else { Enable-ScheduledTask $task -ErrorAction Stop | Out-Null; Start-ScheduledTask $task; Start-Sleep -Milliseconds 1500 }
    Update-Status
  } catch { $u.Detail.Text = "That did not work: $_"; $st.hold = (Get-Date).AddSeconds(8) }
})
$u.ScanAll.Add_Click({
  $mp = 'C:\ProgramData\Microsoft\Windows Defender\Platform\CurrentVersion\MpCmdRun.exe'
  if (-not (Test-Path $mp)) { $mp = 'C:\Program Files\Windows Defender\MpCmdRun.exe' }
  $i = New-Object Diagnostics.ProcessStartInfo $mp, "-Scan -ScanType 3 -File `"$root`""
  $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
  $st.scan = [Diagnostics.Process]::Start($i); $st.out = $st.scan.StandardOutput.ReadToEndAsync(); $st.began = Get-Date
  $u.ScanAll.IsEnabled = $false; Update-Status
})

# Asking Defender for its state takes a moment, so it runs beside the window.
$ps = [powershell]::Create().AddScript('(Get-MpComputerStatus).RealTimeProtectionEnabled'); $ask = $ps.BeginInvoke()
$tick = {
  if ($null -eq $st.rt -and $ask.IsCompleted) { $r = @($ps.EndInvoke($ask)); $st.rt = if ($r.Count) { [bool]$r[0] } else { 'unknown' }; $ps.Dispose() }
  if ($st.scan -and $st.scan.HasExited -and $st.out.IsCompleted) {
    $o = $st.out.Result
    $res = if ($st.scan.ExitCode -eq 0 -and $o -match 'found no threats') { 'clean' } elseif ($o -match 'Threat\s+:|found [1-9]\d* threat') { 'found a threat' } else { 'did not finish' }
    Add-Content -LiteralPath $log -Encoding UTF8 -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  FULL SCAN ${res}: $root"
    $st.scan = $null; $u.ScanAll.IsEnabled = $true
  }
  if (-not $st.hold -or (Get-Date) -gt $st.hold) { $st.hold = $null; Update-Status }
  Update-List
}
& $tick
if ($Shot) {
  # Draws the window to a picture without putting it on screen in front of the user.
  $win.ShowActivated = $false; $win.ShowInTaskbar = $false; $win.WindowStartupLocation = 'Manual'; $win.Left = -5000; $win.Show()
  $win.Dispatcher.Invoke([Action]{}, 'ApplicationIdle')
  $b = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $b.Render($win)
  $p = New-Object Windows.Media.Imaging.PngBitmapEncoder; $p.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b)); $f = [IO.File]::Create($Shot); $p.Save($f); $f.Close(); $win.Close(); exit
}
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromSeconds(2); $timer.Add_Tick($tick); $timer.Start()
[void]$win.ShowDialog(); $timer.Stop()
