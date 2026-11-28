# gen-tokens.ps1 — design/tokens.json is the single source of truth.
# Emits iOS Swift tokens and the web CSS variables so the localhost preview
# and the SwiftUI app can never drift apart.
#
#   powershell -ExecutionPolicy Bypass -File design\gen-tokens.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$json = Get-Content (Join-Path $PSScriptRoot 'tokens.json') -Raw | ConvertFrom-Json
$inv = [System.Globalization.CultureInfo]::InvariantCulture

function Num([object]$v) { return ([double]$v).ToString('0.###', $inv) }

$groups = [ordered]@{ color = @(); radius = @(); space = @(); font = @(); size = @(); duration = @() }
foreach ($p in $json.PSObject.Properties) {
    $parts = $p.Name.Split('.')
    if ($parts.Count -ne 2 -or -not $groups.Contains($parts[0])) {
        throw "bad token key '$($p.Name)' (expected group.name)"
    }
    $groups[$parts[0]] += [pscustomobject]@{ Name = $parts[1]; Value = $p.Value }
}

# ---------------------------------------------------------------- Swift ------
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('// GENERATED FILE - do not edit.')
[void]$sb.AppendLine('// Source: design/tokens.json via design/gen-tokens.ps1')
[void]$sb.AppendLine('import SwiftUI')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('enum Tokens {')

[void]$sb.AppendLine('    enum Colors {')
foreach ($t in $groups.color) {
    $hex = ([string]$t.Value).TrimStart('#')
    if ($hex.Length -eq 6) { $hex += 'FF' }
    if ($hex.Length -ne 8) { throw "color '$($t.Name)' must be #RRGGBB or #RRGGBBAA" }
    [void]$sb.AppendLine(('        static let {0} = Color(rgba: 0x{1})' -f $t.Name, $hex.ToUpperInvariant()))
}
[void]$sb.AppendLine('    }')

[void]$sb.AppendLine('    enum Radii {')
foreach ($t in $groups.radius) {
    [void]$sb.AppendLine(('        static let {0}: CGFloat = {1}' -f $t.Name, (Num $t.Value)))
}
[void]$sb.AppendLine('    }')

[void]$sb.AppendLine('    enum Space {')
foreach ($t in $groups.space) {
    [void]$sb.AppendLine(('        static let s{0}: CGFloat = {1}' -f $t.Name, (Num $t.Value)))
}
[void]$sb.AppendLine('    }')

[void]$sb.AppendLine('    enum Fonts {')
foreach ($t in $groups.font) {
    [void]$sb.AppendLine(('        static let {0}: CGFloat = {1}' -f $t.Name, (Num $t.Value)))
}
[void]$sb.AppendLine('    }')

[void]$sb.AppendLine('    enum Sizes {')
foreach ($t in $groups.size) {
    [void]$sb.AppendLine(('        static let {0}: CGFloat = {1}' -f $t.Name, (Num $t.Value)))
}
[void]$sb.AppendLine('    }')

[void]$sb.AppendLine('    enum Durations {')
foreach ($t in $groups.duration) {
    [void]$sb.AppendLine(('        static let {0}: Double = {1}' -f $t.Name, (Num $t.Value)))
}
[void]$sb.AppendLine('    }')
[void]$sb.AppendLine('}')

$swiftPath = Join-Path $root 'ios\GogoConnect\DesignSystem\Generated\Tokens.swift'
[System.IO.File]::WriteAllText($swiftPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))

# ------------------------------------------------------------------ CSS ------
$css = New-Object System.Text.StringBuilder
[void]$css.AppendLine('/* GENERATED FILE - do not edit.')
[void]$css.AppendLine('   Source: design/tokens.json via design/gen-tokens.ps1 */')
[void]$css.AppendLine(':root {')
foreach ($t in $groups.color) {
    [void]$css.AppendLine(('  --color-{0}: {1};' -f $t.Name, ([string]$t.Value)))
}
foreach ($t in $groups.radius) {
    [void]$css.AppendLine(('  --radius-{0}: {1}px;' -f $t.Name, (Num $t.Value)))
}
foreach ($t in $groups.space) {
    [void]$css.AppendLine(('  --space-{0}: {1}px;' -f $t.Name, (Num $t.Value)))
}
foreach ($t in $groups.font) {
    [void]$css.AppendLine(('  --font-{0}: {1}px;' -f $t.Name, (Num $t.Value)))
}
foreach ($t in $groups.size) {
    [void]$css.AppendLine(('  --size-{0}: {1}px;' -f $t.Name, (Num $t.Value)))
}
foreach ($t in $groups.duration) {
    $ms = [double]$t.Value * 1000
    [void]$css.AppendLine(('  --duration-{0}: {1}ms;' -f $t.Name, (Num $ms)))
}
[void]$css.AppendLine('}')

$cssPath = Join-Path $root 'web\tokens.css'
[System.IO.File]::WriteAllText($cssPath, $css.ToString(), (New-Object System.Text.UTF8Encoding($false)))

$total = ($groups.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
Write-Output ("tokens: {0}  ->  {1}" -f $total, $swiftPath)
Write-Output ("tokens: {0}  ->  {1}" -f $total, $cssPath)
