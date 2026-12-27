# Disk checks for release claims such as "never saved to disk": search a user's data folders for a marker that one run put
# into the app, and list what a session created or changed. A marker is never printed or written by these functions; logs
# use Get-FoundryFingerprint instead. Import with: Import-Module (Join-Path $repo 'tools/uitest/FoundryDisk.psm1') -Force
Set-StrictMode -Version Latest

$script:Latin1 = [Text.Encoding]::GetEncoding(28591)

function New-FoundryMarker {
  <# A marker unique to one run: the prefix, a dash and 32 hex digits. A file that holds it was written during that run. #>
  param([ValidatePattern('^[A-Za-z]+$')][string]$Prefix = 'FM')
  "$Prefix-$([guid]::NewGuid().ToString('N'))"
}

function Get-FoundryFingerprint {
  <# The first 12 hex digits of the SHA-256 of a text, so a log can name a marker without printing it. #>
  param([Parameter(Mandatory)][string]$Text)
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))) -replace '-', '').Substring(0, 12).ToLowerInvariant()
  } finally {
    $sha.Dispose()
  }
}

function Test-FoundryUnder {
  <# True when the path is one of the folders, or is inside one of them (case-insensitive). #>
  param([Parameter(Mandatory)][string]$Path, [string[]]$Folders = @())
  foreach ($folder in $Folders) {
    $trimmed = $folder.TrimEnd('\')
    if ($Path.Equals($trimmed, [StringComparison]::OrdinalIgnoreCase) -or $Path.StartsWith($trimmed + '\', [StringComparison]::OrdinalIgnoreCase)) {
      return $true
    }
  }
  $false
}

function Get-FoundryScanRoots {
  <# The folders where a user's data is kept: local and roaming app data (TEMP is inside local app data), Documents, Desktop
     and Downloads. A folder inside another root is dropped, so each file is visited once. #>
  $candidates = @($env:LOCALAPPDATA, $env:APPDATA, $env:TEMP, [Environment]::GetFolderPath('MyDocuments'), [Environment]::GetFolderPath('Desktop'), (Join-Path $env:USERPROFILE 'Downloads')) |
    Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } |
    ForEach-Object { [IO.Path]::GetFullPath($_).TrimEnd('\') } |
    Select-Object -Unique
  @($candidates | Where-Object {
      $folder = $_
      -not ($candidates | Where-Object { $_ -ne $folder -and (Test-FoundryUnder -Path $folder -Folders @($_)) })
    })
}

function Get-FoundryFilesUnder {
  <# Every file under the folders, without following junctions or symbolic links. A folder that cannot be listed is counted
     in UnreadableFolders, so a short walk is never reported as a clean one. #>
  param([Parameter(Mandatory)][string[]]$Roots, [string[]]$Exclude = @())
  $files = [Collections.Generic.List[string]]::new()
  $unreadableFolders = 0
  $stack = [Collections.Generic.Stack[string]]::new()
  foreach ($root in $Roots) {
    if (Test-Path -LiteralPath $root -PathType Container) { $stack.Push($root) }
  }
  while ($stack.Count -gt 0) {
    $folder = $stack.Pop()
    if (Test-FoundryUnder -Path $folder -Folders $Exclude) { continue }
    try {
      $subfolders = [IO.Directory]::GetDirectories($folder)
      $entries = [IO.Directory]::GetFiles($folder)
    } catch {
      $unreadableFolders++
      continue
    }
    foreach ($sub in $subfolders) {
      try {
        if (([IO.File]::GetAttributes($sub) -band [IO.FileAttributes]::ReparsePoint) -eq 0) { $stack.Push($sub) }
      } catch {
        $unreadableFolders++
      }
    }
    foreach ($file in $entries) {
      if (-not (Test-FoundryUnder -Path $file -Folders $Exclude)) { $files.Add($file) }
    }
  }
  [pscustomobject]@{ Files = $files; UnreadableFolders = $unreadableFolders }
}

function Find-FoundryMarkerFiles {
  <# Searches every file under the roots for any marker written as UTF-8 or as UTF-16LE bytes, which is how a text file or a
     Windows text store holds it. Returns the paths that match, never the marker. Files over MaxBytes are listed in
     OverSizeLimit and not read; files that cannot be opened are listed in Unreadable. A copy the app compressed or
     encrypted would not match. #>
  param([Parameter(Mandatory)][string[]]$Roots, [Parameter(Mandatory)][string[]]$Markers, [string[]]$Exclude = @(), [long]$MaxBytes = 16MB)
  $needles = [Collections.Generic.List[string]]::new()
  foreach ($marker in $Markers) {
    $needles.Add($script:Latin1.GetString([Text.Encoding]::UTF8.GetBytes($marker)))
    $needles.Add($script:Latin1.GetString([Text.Encoding]::Unicode.GetBytes($marker)))
  }
  $walk = Get-FoundryFilesUnder -Roots $Roots -Exclude $Exclude
  $hits = [Collections.Generic.List[string]]::new()
  $unreadable = [Collections.Generic.List[string]]::new()
  $overSize = [Collections.Generic.List[string]]::new()
  $searched = 0
  [long]$bytes = 0
  foreach ($path in $walk.Files) {
    $stream = $null
    $buffer = [byte[]]::new(0)
    $read = 0
    try {
      $stream = [IO.FileStream]::new($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
      $length = $stream.Length
      if ($length -gt $MaxBytes) {
        $overSize.Add($path)
        continue
      }
      $buffer = [byte[]]::new([int]$length)
      while ($read -lt $length) {
        $n = $stream.Read($buffer, $read, [int]($length - $read))
        if ($n -le 0) { break }
        $read += $n
      }
    } catch {
      $unreadable.Add($path)
      continue
    } finally {
      if ($stream) { $stream.Dispose() }
    }
    $searched++
    $bytes += $read
    $text = $script:Latin1.GetString($buffer, 0, $read)
    foreach ($needle in $needles) {
      if ($text.IndexOf($needle, [StringComparison]::Ordinal) -ge 0) {
        $hits.Add($path)
        break
      }
    }
  }
  [pscustomobject]@{
    Searched = $searched; Bytes = $bytes; Hits = @($hits); Unreadable = @($unreadable); OverSizeLimit = @($overSize)
    UnreadableFolders = $walk.UnreadableFolders
  }
}

function Get-FoundryTreeSnapshot {
  <# The size and last write time of every file under the roots. Compare two snapshots with Compare-FoundryTree. #>
  param([Parameter(Mandatory)][string[]]$Roots, [string[]]$Exclude = @())
  $walk = Get-FoundryFilesUnder -Roots $Roots -Exclude $Exclude
  $map = @{}
  foreach ($file in $walk.Files) {
    try {
      $info = [IO.FileInfo]::new($file)
      $map[$file] = '{0}|{1}' -f $info.Length, $info.LastWriteTimeUtc.Ticks
    } catch {
      $map[$file] = 'unreadable'
    }
  }
  [pscustomobject]@{ Files = $map; UnreadableFolders = $walk.UnreadableFolders }
}

function Compare-FoundryTree {
  <# The files created, changed (size or write time) and removed between two snapshots. Other processes can cause these
     too, so a change is not attributed to the app by this function alone. #>
  param([Parameter(Mandatory)]$Before, [Parameter(Mandatory)]$After)
  $created = [Collections.Generic.List[string]]::new()
  $changed = [Collections.Generic.List[string]]::new()
  $removed = [Collections.Generic.List[string]]::new()
  foreach ($file in $After.Files.Keys) {
    if (-not $Before.Files.ContainsKey($file)) {
      $created.Add($file)
    } elseif ($Before.Files[$file] -ne $After.Files[$file]) {
      $changed.Add($file)
    }
  }
  foreach ($file in $Before.Files.Keys) {
    if (-not $After.Files.ContainsKey($file)) { $removed.Add($file) }
  }
  [pscustomobject]@{ Created = @($created); Changed = @($changed); Removed = @($removed) }
}

function Get-FoundryClipboardText {
  <# The clipboard's text, read by a separate Windows PowerShell process, because Get-Clipboard needs an STA thread and
     PowerShell 7 can run on an MTA one. #>
  $lines = & powershell.exe -NoProfile -STA -Command 'Get-Clipboard -Raw' 2>$null
  ($lines -join "`n")
}

Export-ModuleMember -Function New-FoundryMarker, Get-FoundryFingerprint, Test-FoundryUnder, Get-FoundryScanRoots, Get-FoundryFilesUnder, Find-FoundryMarkerFiles, Get-FoundryTreeSnapshot, Compare-FoundryTree, Get-FoundryClipboardText
