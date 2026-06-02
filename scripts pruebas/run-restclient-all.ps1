$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $PSScriptRoot)
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
[System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }
[System.Net.ServicePointManager]::Expect100Continue = $false

$restDir = Join-Path $PWD "backendnode/restclient"
$files = Get-ChildItem $restDir -Filter *.http | Sort-Object Name

function Parse-HttpFile {
    param([string]$Path)

    $lines = Get-Content -Path $Path
    $vars = @{}
    foreach ($ln in $lines) {
        if ($ln -match '^\s*@([A-Za-z0-9_]+)\s*=\s*(.*)$') {
            $vars[$matches[1]] = $matches[2].Trim()
        }
    }

    $text = [string]::Join("`n", $lines)
    $parts = [regex]::Split($text, '(?m)^###\s*') | Where-Object { $_.Trim().Length -gt 0 }
    $reqs = @()

    foreach ($part in $parts) {
        $pLines = $part -split "`n"
        $i = 0
        while ($i -lt $pLines.Count -and [string]::IsNullOrWhiteSpace($pLines[$i])) { $i++ }
        if ($i -ge $pLines.Count) { continue }

        $name = $pLines[$i].Trim(); $i++
        while ($i -lt $pLines.Count -and [string]::IsNullOrWhiteSpace($pLines[$i])) { $i++ }
        if ($i -ge $pLines.Count) { continue }

        if ($pLines[$i] -notmatch '^(GET|POST|PUT|DELETE|PATCH|HEAD|OPTIONS)\s+(\S+)') { continue }
        $method = $matches[1]
        $url = $matches[2]
        $i++

        $headers = @{}
        while ($i -lt $pLines.Count) {
            $line = $pLines[$i].TrimEnd("`r")
            if ([string]::IsNullOrWhiteSpace($line)) { $i++; break }
            if ($line.TrimStart().StartsWith("#")) { $i++; continue }
            if ($line -match '^([^:]+):\s*(.*)$') {
                $headers[$matches[1].Trim()] = $matches[2].Trim()
            }
            $i++
        }

        $body = ""
        if ($i -lt $pLines.Count) {
            $body = [string]::Join("`n", ($pLines[$i..($pLines.Count-1)]))
            $body = $body.Trim()
        }

        $reqs += [pscustomobject]@{
            File = [System.IO.Path]::GetFileName($Path)
            Name = $name
            Method = $method
            Url = $url
            Headers = $headers
            Body = $body
        }
    }

    return [pscustomobject]@{ Vars = $vars; Requests = $reqs }
}

function Resolve-Placeholders {
    param([string]$Text, [hashtable]$Vars)

    if ([string]::IsNullOrEmpty($Text)) { return $Text }

    return ([regex]::Replace($Text, '\{\{\s*([A-Za-z0-9_]+)\s*\}\}', {
        param($m)
        $k = $m.Groups[1].Value
        if ($Vars.ContainsKey($k)) { return [string]$Vars[$k] }
        return $m.Value
    }))
}

$globalVars = @{}
$allReqs = @()
foreach ($f in $files) {
    $parsed = Parse-HttpFile -Path $f.FullName
    foreach ($k in $parsed.Vars.Keys) {
        if (-not $globalVars.ContainsKey($k)) { $globalVars[$k] = $parsed.Vars[$k] }
    }
    $allReqs += $parsed.Requests
}

$base = $globalVars["baseUrl"]

# Login admin/user to hydrate tokens used by other requests.
try {
    $adminPayload = @{ email = $globalVars["adminEmail"]; password = $globalVars["adminPassword"] } | ConvertTo-Json
    $adminResp = Invoke-RestMethod -Method Post -Uri "$base/api/auth" -Body $adminPayload -ContentType "application/json"
    if ($adminResp.jwt) { $globalVars["adminToken"] = $adminResp.jwt }
} catch {}

try {
    $userPayload = @{ email = $globalVars["userEmail"]; password = $globalVars["userPassword"] } | ConvertTo-Json
    $userResp = Invoke-RestMethod -Method Post -Uri "$base/api/auth" -Body $userPayload -ContentType "application/json"
    if ($userResp.jwt) {
        $globalVars["userToken"] = $userResp.jwt
        $globalVars["tokenUsuario"] = $userResp.jwt
    }
} catch {}

$results = New-Object System.Collections.Generic.List[object]

foreach ($r in $allReqs) {
    $url = Resolve-Placeholders -Text $r.Url -Vars $globalVars

    $headers = @{}
    foreach ($hk in $r.Headers.Keys) {
        $headers[$hk] = Resolve-Placeholders -Text ([string]$r.Headers[$hk]) -Vars $globalVars
    }

    $body = Resolve-Placeholders -Text $r.Body -Vars $globalVars

    $status = $null
    $ok2xx = $false
    $note = ""

    for ($attempt = 1; $attempt -le 2; $attempt++) {
        try {
            if ($headers.ContainsKey("Content-Type") -and $headers["Content-Type"] -like "multipart/form-data*" -and $body -match '<\s+(.+)$') {
                $rawPath = $matches[1].Trim()
                $filePath = Join-Path (Split-Path (Join-Path $restDir $r.File) -Parent) $rawPath
                $filePath = [System.IO.Path]::GetFullPath($filePath)

                if (Test-Path $filePath) {
                    $h2 = @{}
                    foreach ($k in $headers.Keys) {
                        if ($k -ne "Content-Type") { $h2[$k] = $headers[$k] }
                    }
                    $form = @{ file = Get-Item $filePath }
                    $resp = Invoke-WebRequest -Method $r.Method -Uri $url -Headers $h2 -Form $form -UseBasicParsing
                    $status = [int]$resp.StatusCode
                } else {
                    $status = 0
                    $note = "archivo no encontrado: $filePath"
                }
            } elseif (-not [string]::IsNullOrWhiteSpace($body)) {
                $ct = $headers["Content-Type"]
                $h2 = @{}
                foreach ($k in $headers.Keys) {
                    if ($k -ne "Content-Type") { $h2[$k] = $headers[$k] }
                }
                $resp = Invoke-WebRequest -Method $r.Method -Uri $url -Headers $h2 -Body $body -ContentType $ct -UseBasicParsing
                $status = [int]$resp.StatusCode
            } else {
                $resp = Invoke-WebRequest -Method $r.Method -Uri $url -Headers $headers -UseBasicParsing
                $status = [int]$resp.StatusCode
            }

            $ok2xx = $status -ge 200 -and $status -lt 300
            break
        } catch {
            $status = -1
            if ($_.Exception.Response) {
                try { $status = [int]$_.Exception.Response.StatusCode.value__ } catch { $status = -1 }
            }
            $ok2xx = $false
            $note = $_.Exception.Message

            # Retry only transport-level failures (no HTTP status available).
            if ($status -ne -1 -or $attempt -eq 2) {
                break
            }
        }
    }

    $results.Add([pscustomobject]@{
        File = $r.File
        Name = $r.Name
        Method = $r.Method
        Url = $url
        Status = $status
        Success2xx = $ok2xx
        Note = $note
    }) | Out-Null
}

$outDir = Join-Path $PWD "scripts pruebas"
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
$outFile = Join-Path $outDir "restclient-results.csv"
$results | Export-Csv -Path $outFile -NoTypeInformation -Encoding UTF8

$okCount = ($results | Where-Object { $_.Success2xx }).Count
$non2xx = ($results | Where-Object { -not $_.Success2xx }).Count
Write-Host "TOTAL=$($results.Count) OK_2XX=$okCount NON_2XX=$non2xx"
Write-Host "Reporte CSV: $outFile"
$results | Sort-Object File, Name | Format-Table File, Name, Method, Status, Success2xx -AutoSize
