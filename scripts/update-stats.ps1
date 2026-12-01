# Generate self-hosted radical-themed GitHub Stats and Top Languages SVGs.
# Runs cleanly on Windows PowerShell 5.1 and PowerShell 7 (ubuntu-latest).

[CmdletBinding()]
param(
    [string]$User = 'gautamkr0104',
    [string]$StatsOut = 'assets/github_stats.svg',
    [string]$LangsOut = 'assets/top_langs.svg',
    [string]$Token = $env:GITHUB_TOKEN
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Token)) {
    throw 'GITHUB_TOKEN or -Token is required to query the GitHub GraphQL API.'
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
}

$query = @'
query($username: String!) {
  user(login: $username) {
    name
    contributionsCollection {
      totalCommitContributions
      restrictedContributionsCount
      totalPullRequestContributions
      totalIssueContributions
    }
    pullRequests(first: 1) { totalCount }
    openIssues: issues(states: OPEN) { totalCount }
    closedIssues: issues(states: CLOSED) { totalCount }
    repositoriesContributedTo(first: 1, contributionTypes: [COMMIT, ISSUE, PULL_REQUEST, REPOSITORY]) {
      totalCount
    }
    repositories(first: 100, ownerAffiliations: OWNER, isFork: false) {
      nodes {
        stargazerCount
        languages(first: 10, orderBy: {field: SIZE, direction: DESC}) {
          edges {
            size
            node {
              name
              color
            }
          }
        }
      }
    }
  }
}
'@

$body = @{
    query     = $query
    variables = @{ username = $User }
} | ConvertTo-Json -Depth 4

$headers = @{
    Authorization = "Bearer $Token"
    'User-Agent'  = 'profile-stats-generator'
    Accept        = 'application/vnd.github+json'
}

$resp = Invoke-RestMethod -Method Post -Uri 'https://api.github.com/graphql' -Headers $headers -Body $body -ContentType 'application/json'
if ($resp.PSObject.Properties['errors'] -and $resp.errors) {
    throw ("GitHub GraphQL error: " + ($resp.errors | ConvertTo-Json -Compress))
}

$u = $resp.data.user
$stars = 0
$langBytes = @{}
$langColors = @{}

foreach ($repo in $u.repositories.nodes) {
    $stars += [int]$repo.stargazerCount
    if ($repo.languages -and $repo.languages.edges) {
        foreach ($edge in $repo.languages.edges) {
            $name = $edge.node.name
            $size = [double]$edge.size
            if (-not $langBytes.ContainsKey($name)) {
                $langBytes[$name] = 0.0
                $langColors[$name] = if ($edge.node.color) { $edge.node.color } else { '#8b5cf6' }
            }
            $langBytes[$name] += $size
        }
    }
}

$commits = [int]$u.contributionsCollection.totalCommitContributions + [int]$u.contributionsCollection.restrictedContributionsCount
$prs = [int]$u.pullRequests.totalCount
$issues = [int]$u.openIssues.totalCount + [int]$u.closedIssues.totalCount
$contribs = [int]$u.repositoriesContributedTo.totalCount
$displayName = if ($u.name) { $u.name } else { $User }
$escapedTitle = [System.Security.SecurityElement]::Escape("$displayName's GitHub Stats")

# Compute percentile-inspired grade & ring dashoffset (circumference ~251.3 for r=40)
$score = ($commits * 0.5) + ($prs * 4.0) + ($issues * 2.0) + ($stars * 6.0) + ($contribs * 5.0)
$grade = if ($score -ge 450) { 'S' } elseif ($score -ge 300) { 'A+' } elseif ($score -ge 200) { 'A' } elseif ($score -ge 120) { 'A-' } elseif ($score -ge 60) { 'B+' } else { 'B' }
$pct = [Math]::Min(0.95, [Math]::Max(0.25, $score / 500.0))
$circumference = 251.33
$dashOffset = [Math]::Round($circumference * (1.0 - $pct), 2)

$statsSvg = @"
<svg width="450" height="195" viewBox="0 0 450 195" fill="none" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="$escapedTitle">
  <rect x="0.5" y="0.5" rx="6" width="449" height="194" fill="#141321" stroke="#141321"/>
  <text x="25" y="34" font-family="'Segoe UI', Ubuntu, Sans-Serif" font-size="18" font-weight="700" fill="#fe428e">$escapedTitle</text>

  <g font-family="'Segoe UI', Ubuntu, Sans-Serif" font-size="13.5" fill="#a9fef7">
    <g transform="translate(25, 58)">
      <circle cx="7" cy="6" r="5" fill="#f8d847" fill-opacity="0.2" stroke="#f8d847" stroke-width="1.4"/>
      <text x="22" y="10" font-weight="600">Total Stars Earned:</text>
      <text x="225" y="10" font-weight="700" text-anchor="end">$stars</text>
    </g>
    <g transform="translate(25, 83)">
      <circle cx="7" cy="6" r="5" fill="#f8d847" fill-opacity="0.2" stroke="#f8d847" stroke-width="1.4"/>
      <text x="22" y="10" font-weight="600">Total Commits:</text>
      <text x="225" y="10" font-weight="700" text-anchor="end">$commits</text>
    </g>
    <g transform="translate(25, 108)">
      <circle cx="7" cy="6" r="5" fill="#f8d847" fill-opacity="0.2" stroke="#f8d847" stroke-width="1.4"/>
      <text x="22" y="10" font-weight="600">Total PRs:</text>
      <text x="225" y="10" font-weight="700" text-anchor="end">$prs</text>
    </g>
    <g transform="translate(25, 133)">
      <circle cx="7" cy="6" r="5" fill="#f8d847" fill-opacity="0.2" stroke="#f8d847" stroke-width="1.4"/>
      <text x="22" y="10" font-weight="600">Total Issues:</text>
      <text x="225" y="10" font-weight="700" text-anchor="end">$issues</text>
    </g>
    <g transform="translate(25, 158)">
      <circle cx="7" cy="6" r="5" fill="#f8d847" fill-opacity="0.2" stroke="#f8d847" stroke-width="1.4"/>
      <text x="22" y="10" font-weight="600">Contributed to:</text>
      <text x="225" y="10" font-weight="700" text-anchor="end">$contribs</text>
    </g>
  </g>

  <g transform="translate(355, 105)">
    <circle cx="0" cy="0" r="40" stroke="#fe428e" stroke-opacity="0.2" stroke-width="6" fill="none"/>
    <circle cx="0" cy="0" r="40" stroke="#fe428e" stroke-width="6" stroke-linecap="round" stroke-dasharray="$circumference" stroke-dashoffset="$dashOffset" transform="rotate(-90)" fill="none"/>
    <text x="0" y="9" text-anchor="middle" font-family="'Segoe UI', Ubuntu, Sans-Serif" font-size="26" font-weight="800" fill="#a9fef7">$grade</text>
  </g>
</svg>
"@

# Build Top 6 Languages SVG matching compact radical style
$topLangs = @($langBytes.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 6)
$topSum = 0.0
foreach ($entry in $topLangs) { $topSum += [double]$entry.Value }
if ($topSum -le 0) { $topSum = 1.0 }

$barWidth = 310.0
$barX = 25.0
$barSegments = New-Object System.Collections.Generic.List[string]
$legendItems = New-Object System.Collections.Generic.List[string]

$idx = 0
foreach ($entry in $topLangs) {
    $pctVal = ([double]$entry.Value / $topSum) * 100.0
    $segW = [Math]::Max(2.0, [Math]::Round(($pctVal / 100.0) * $barWidth, 2))
    if ($idx -eq ($topLangs.Count - 1)) {
        $segW = [Math]::Max(2.0, [Math]::Round((25.0 + $barWidth) - $barX, 2))
    }
    $color = $langColors[$entry.Key]
    $barSegments.Add("<rect x=`"$barX`" y=`"52`" width=`"$segW`" height=`"8`" fill=`"$color`"/>")
    $barX = [Math]::Round($barX + $segW, 2)

    $col = $idx % 2
    $row = [Math]::Floor($idx / 2)
    $lx = 25 + ($col * 165)
    $ly = 86 + ($row * 26)
    $label = [System.Security.SecurityElement]::Escape($entry.Key)
    $pctText = ('{0:N2}%' -f $pctVal)
    $legendItems.Add("<g transform=`"translate($lx, $ly)`"><circle cx=`"5`" cy=`"-4`" r=`"5`" fill=`"$color`"/><text x=`"15`" y=`"0`" font-family=`"'Segoe UI', Ubuntu, Sans-Serif`" font-size=`"12.5`" fill=`"#a9fef7`">$label $pctText</text></g>")
    $idx++
}

$langsSvg = @"
<svg width="360" height="195" viewBox="0 0 360 195" fill="none" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Most Used Languages">
  <defs>
    <clipPath id="langBarClip">
      <rect x="25" y="52" width="310" height="8" rx="4"/>
    </clipPath>
  </defs>
  <rect x="0.5" y="0.5" rx="6" width="359" height="194" fill="#141321" stroke="#141321"/>
  <text x="25" y="34" font-family="'Segoe UI', Ubuntu, Sans-Serif" font-size="18" font-weight="700" fill="#fe428e">Most Used Languages</text>
  <g clip-path="url(#langBarClip)">
    $($barSegments -join "`n    ")
  </g>
  $($legendItems -join "`n  ")
</svg>
"@

$utf8 = New-Object System.Text.UTF8Encoding($false)
foreach ($pair in @(@{ Path = $StatsOut; Body = $statsSvg }, @{ Path = $LangsOut; Body = $langsSvg })) {
    $parent = Split-Path -Parent $pair.Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [IO.File]::WriteAllText($pair.Path, $pair.Body.Trim() + "`n", $utf8)
}

Write-Host "Generated $StatsOut and $LangsOut (Commits=$commits, PRs=$prs, Issues=$issues, Stars=$stars, Grade=$grade)"
