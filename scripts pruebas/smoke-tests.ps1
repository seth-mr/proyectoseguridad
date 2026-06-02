[CmdletBinding()]
param(
    [string]$BackendUrl = 'https://localhost:3443',
    [string]$FrontendUrl = 'https://localhost:8443'
)

$ErrorActionPreference = 'Stop'
[System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }

function Write-Step {
    param([string]$Message)
    Write-Host "[smoke] $Message"
}

function Fail {
    param([string]$Message)
    throw $Message
}

function Invoke-JsonRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Url,
        [hashtable]$Headers,
        $Body
    )

    $params = @{
        Uri             = $Url
        Method          = $Method
        UseBasicParsing = $true
    }

    if ($Headers) {
        $params.Headers = $Headers
    }

    if ($null -ne $Body) {
        $params.ContentType = 'application/json'
        $params.Body = $Body | ConvertTo-Json -Depth 10 -Compress
    }

    try {
        $response = Invoke-WebRequest @params
        $raw = $response.Content
        $json = $null
        if ($raw) {
            try {
                $json = $raw | ConvertFrom-Json
            }
            catch {
                $json = $null
            }
        }

        return [pscustomobject]@{
            StatusCode = [int]$response.StatusCode
            Raw        = $raw
            Json       = $json
            Headers    = $response.Headers
        }
    }
    catch {
        if (-not $_.Exception.Response) {
            throw
        }

        $response = $_.Exception.Response
        $reader = New-Object System.IO.StreamReader($response.GetResponseStream())
        $raw = $reader.ReadToEnd()
        $json = $null
        if ($raw) {
            try {
                $json = $raw | ConvertFrom-Json
            }
            catch {
                $json = $null
            }
        }

        return [pscustomobject]@{
            StatusCode = [int]$response.StatusCode
            Raw        = $raw
            Json       = $json
            Headers    = $response.Headers
        }
    }
}

$createdCategoryId = $null
$tempDir = Join-Path $env:TEMP ("proyecto-seguridad-smoke-" + [guid]::NewGuid().ToString('N'))

try {
    New-Item -ItemType Directory -Path $tempDir | Out-Null

    Write-Step 'Admin login on backend'
    $adminLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportea@gmail.com'
        password = 'Administrador1234@'
    }
    if ($adminLogin.StatusCode -ne 200 -or -not $adminLogin.Json.jwt -or $adminLogin.Json.rol -ne 'Administrador') {
        Fail 'Admin login failed.'
    }

    Write-Step 'User login on backend'
    $userLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportec@gmail.com'
        password = 'Usuario1234@'
    }
    if ($userLogin.StatusCode -ne 200 -or -not $userLogin.Json.jwt -or $userLogin.Json.rol -ne 'Usuario') {
        Fail 'User login failed.'
    }

    Write-Step 'Invalid backend login is rejected'
    $badLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportea@gmail.com'
        password = 'incorrecta'
    }
    if ($badLogin.StatusCode -ne 401) {
        Fail "Invalid login returned unexpected status $($badLogin.StatusCode)."
    }

    Write-Step 'User can read categories'
    $categorias = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/categorias" -Headers @{ Authorization = "Bearer $($userLogin.Json.jwt)" }
    if ($categorias.StatusCode -ne 200 -or -not $categorias.Json) {
        Fail 'Protected categories read failed for regular user.'
    }

    Write-Step 'User cannot create categories'
    $userCreate = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/categorias" -Headers @{ Authorization = "Bearer $($userLogin.Json.jwt)" } -Body @{
        nombre = 'categoria-prohibida-smoke'
    }
    if ($userCreate.StatusCode -ne 401) {
        Fail "Regular user create returned unexpected status $($userCreate.StatusCode)."
    }

    Write-Step 'Admin can create and delete a category'
    $categoryName = 'categoria-smoke-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $adminCreate = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/categorias" -Headers @{ Authorization = "Bearer $($adminLogin.Json.jwt)" } -Body @{
        nombre = $categoryName
    }
    if (($adminCreate.StatusCode -notin @(200, 201)) -or -not $adminCreate.Json.id) {
        Fail "Admin create returned unexpected result: $($adminCreate.StatusCode)."
    }
    $createdCategoryId = $adminCreate.Json.id

    $deleteCategory = Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers @{ Authorization = "Bearer $($adminLogin.Json.jwt)" }
    if ($deleteCategory.StatusCode -notin @(200, 204)) {
        Fail "Admin delete returned unexpected status $($deleteCategory.StatusCode)."
    }
    $createdCategoryId = $null

    Write-Step 'Frontend login form authenticates against backend'
    $cookieFile = Join-Path $tempDir 'frontend-cookies.txt'
    $bodyFile = Join-Path $tempDir 'frontend-body.html'
    $loginHtml = & curl.exe -k -s -c $cookieFile "$FrontendUrl/Auth"
    $tokenMatch = [regex]::Match($loginHtml, 'name="__RequestVerificationToken" type="hidden" value="([^"]+)"')
    if (-not $tokenMatch.Success) {
        Fail 'Frontend antiforgery token was not found.'
    }

    $finalUrl = & curl.exe -k -s -L -o $bodyFile -b $cookieFile -c $cookieFile -X POST "$FrontendUrl/Auth" --data-urlencode 'Email=cuentadesoportec@gmail.com' --data-urlencode 'Password=Usuario1234@' --data-urlencode ("__RequestVerificationToken=" + $tokenMatch.Groups[1].Value) -w '%{url_effective}'
    $cookieText = Get-Content $cookieFile -Raw
    if ($finalUrl -ne "$FrontendUrl/" -or $cookieText -notmatch '\.frontendnet') {
        Fail 'Frontend login did not produce the expected redirect or auth cookie.'
    }

    Write-Host 'Smoke tests passed.'
}
catch {
    Write-Error $_
    exit 1
}
finally {
    if ($createdCategoryId) {
        try {
            $cleanupLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
                email = 'cuentadesoportea@gmail.com'
                password = 'Administrador1234@'
            }
            if ($cleanupLogin.StatusCode -eq 200 -and $cleanupLogin.Json.jwt) {
                Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers @{ Authorization = "Bearer $($cleanupLogin.Json.jwt)" } | Out-Null
            }
        }
        catch {
        }
    }

    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force
    }
}
