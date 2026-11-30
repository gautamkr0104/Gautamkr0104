# Refresh the "Achievements" block in the profile README from the public profile page.
#
# GitHub does not expose achievements through its API, so this scrapes the
# public profile tab, downloads the official badge art, and rewrites the
# block between the achievements markers in README.md.
#
# Runs on Windows PowerShell 5.1 and PowerShell 7 (GitHub Actions ubuntu).

[CmdletBinding()]
param(
    [string]$User = 'gautamkr0104',
    [string]$Readme = 'README.md',
    [string]$AssetsDir = 'assets/achievements',
    [string]$Source = ''
)

$ErrorActionPreference = 'Stop'

$achievementsUrl = 'https://github.com/' + $User + '?tab=achievements'

if (-not $Source) {
    $Source = $achievementsUrl
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
    # Already configured on newer runtimes.
}

$startMarker = '<!-- achievements:start -->'
$endMarker = '<!-- achievements:end -->'

$html = (Invoke-WebRequest -UseBasicParsing -Uri $Source -Headers @{
    'User-Agent' = 'profile-achievements-refresh'
    'Accept'     = 'text/html'
}).Content

# Earned badges are rendered twice (desktop + mobile sidebars), so de-duplicate.
$pattern = '<a href="[^"]*[?&]achievement=(?<slug>[A-Za-z0-9-]+)[^"]*"[^>]*>\s*<img src="(?<src>https://github\.githubassets\.com/assets/[^"]+)"[^>]*alt="Achievement: (?<name>[^"]+)"'

$earned = @()
$seen = @{}
foreach ($m in [regex]::Matches($html, $pattern)) {
    $slug = $m.Groups['slug'].Value
    if ($seen.ContainsKey($slug)) { continue }
    $seen[$slug] = $true
    $earned += [pscustomobject]@{
        Slug = $slug
        Src  = $m.Groups['src'].Value
        Name = $m.Groups['name'].Value
    }
}

if ($earned.Count -eq 0) {
    Write-Host "No earned achievements found for $User; leaving README untouched."
    exit 0
}

if (-not (Test-Path -LiteralPath $AssetsDir)) {
    New-Item -ItemType Directory -Path $AssetsDir -Force | Out-Null
}

# Built from code points so the script stays pure ASCII (Windows PowerShell 5.1
# would otherwise mis-decode a UTF-8 file without a BOM).
$medal = [char]::ConvertFromUtf32(0x1F396) + [char]0xFE0F

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('### ' + $medal + ' Achievements')
$lines.Add('')
$lines.Add('<p>')
foreach ($item in $earned) {
    $png = Join-Path $AssetsDir ($item.Slug + '.png')
    Invoke-WebRequest -UseBasicParsing -Uri $item.Src -OutFile $png -Headers @{
        'User-Agent' = 'profile-achievements-refresh'
    }
    $name = $item.Name.Replace('&', '&amp;').Replace('"', '&quot;')
    $rel = './' + (($png -replace '\\', '/').TrimStart('./'))
    $lines.Add("  <a href=`"$achievementsUrl`" title=`"$name`"><img src=`"$rel`" width=`"64`" height=`"64`" alt=`"Achievement: $name`" /></a>")
}
$lines.Add('</p>')
$lines.Add('')
$lines.Add("<sub>Synced from the public profile &mdash; $($earned.Count) earned.</sub>")

$block = $startMarker + "`n" + ($lines -join "`n") + "`n" + $endMarker

$utf8 = New-Object System.Text.UTF8Encoding($false)
$readmePath = (Resolve-Path -LiteralPath $Readme).ProviderPath
$text = [IO.File]::ReadAllText($readmePath, $utf8)

if ($text.Contains($startMarker) -and $text.Contains($endMarker)) {
    $regex = [regex]::Escape($startMarker) + '[\s\S]*?' + [regex]::Escape($endMarker)
    $updated = [regex]::Replace($text, $regex, $block.Replace('$', '$$'), 'None')
} else {
    Write-Warning "Markers not found in $Readme; nothing written."
    exit 1
}

if ($updated -ne $text) {
    [IO.File]::WriteAllText($readmePath, $updated, $utf8)
    Write-Host "Updated $Readme with $($earned.Count) achievements: $($earned.Name -join ', ')"
} else {
    Write-Host "No changes needed; $($earned.Count) achievements already current."
}
