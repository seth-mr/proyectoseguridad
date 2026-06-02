[CmdletBinding()]
param(
    [string]$BackendUrl = 'https://127.0.0.1:3443'
)

$ErrorActionPreference = 'Stop'
[System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }

$createdCategoryId = $null
$createdProductId = $null
$createdArchivoId = $null
$tempDir = Join-Path $env:TEMP ("proyecto-seguridad-api-" + [guid]::NewGuid().ToString('N'))
$results = New-Object System.Collections.Generic.List[object]

function Write-Step {
    param([string]$Message)
    Write-Host "[api-test] $Message"
}

function Invoke-JsonRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Url,
        [hashtable]$Headers,
        $Body
    )

    $bodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.response.txt')
    $curlArgs = @(
        '-k',
        '-s',
        '-S',
        '-o', $bodyFile,
        '-w', '%{http_code}',
        '-X', $Method,
        '-H', 'Connection: close'
    )

    if ($Headers) {
        foreach ($key in $Headers.Keys) {
            $curlArgs += @('-H', "${key}: $($Headers[$key])")
        }
    }

    if ($null -ne $Body) {
        $requestBodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.request.json')
        $Body | ConvertTo-Json -Depth 20 -Compress | Set-Content -Path $requestBodyFile -Encoding UTF8
        $curlArgs += @('-H', 'Content-Type: application/json', '--data-binary', "@$requestBodyFile")
    }

    $curlArgs += $Url
    $statusText = & curl.exe @curlArgs
    if ($LASTEXITCODE -ne 0) {
        throw "curl fallo con codigo $LASTEXITCODE al llamar $Method $Url"
    }

    $raw = ''
    if (Test-Path $bodyFile) {
        $raw = Get-Content $bodyFile -Raw
    }

    return Convert-RawResponse ([int]$statusText) $raw $null
}

function Invoke-MultipartRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Token,
        [Parameter(Mandatory = $true)][string]$FilePath
    )

    $bodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.txt')
    $curlArgs = @(
        '-k',
        '-s',
        '-S',
        '-o', $bodyFile,
        '-w', '%{http_code}',
        '-X', $Method,
        '-H', 'Connection: close',
        '-H', "Authorization: Bearer $Token",
        '-F', "file=@$FilePath;type=image/jpeg",
        $Url
    )

    $statusCode = [int](& curl.exe @curlArgs)
    if ($LASTEXITCODE -ne 0) {
        throw "curl fallo con codigo $LASTEXITCODE al llamar $Method $Url"
    }
    $raw = ''
    if (Test-Path $bodyFile) {
        $raw = Get-Content $bodyFile -Raw
    }

    return Convert-RawResponse $statusCode $raw $null
}

function Convert-Response {
    param($Response)

    return Convert-RawResponse ([int]$Response.StatusCode) $Response.Content $Response.Headers
}

function Convert-RawResponse {
    param(
        [int]$StatusCode,
        [string]$Raw,
        $Headers
    )

    $json = $null
    if ($Raw) {
        try {
            $json = $Raw | ConvertFrom-Json
        }
        catch {
            $json = $null
        }
    }

    [pscustomobject]@{
        StatusCode = $StatusCode
        Raw        = $Raw
        Json       = $json
        Headers    = $Headers
    }
}

function AuthHeader {
    param([string]$Token)
    @{ Authorization = "Bearer $Token" }
}

function Expect-Status {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)]$Response,
        [Parameter(Mandatory = $true)][int[]]$Expected
    )

    $ok = $Expected -contains $Response.StatusCode
    $results.Add([pscustomobject]@{
        Test     = $Name
        Expected = ($Expected -join ',')
        Actual   = $Response.StatusCode
        Result   = $(if ($ok) { 'OK' } else { 'FAIL' })
    }) | Out-Null

    if (-not $ok) {
        throw "$Name regreso $($Response.StatusCode), se esperaba $($Expected -join ','). Respuesta: $($Response.Raw)"
    }
}

try {
    New-Item -ItemType Directory -Path $tempDir | Out-Null

    Write-Step 'Auth: login valido e invalido'
    $adminLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportea@gmail.com'
        password = 'Administrador1234@'
    }
    Expect-Status 'POST /api/auth admin valido' $adminLogin @(200)
    if (-not $adminLogin.Json.jwt -or -not $adminLogin.Json.refreshToken) {
        throw 'El login admin no regreso jwt y refreshToken.'
    }

    $userLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportec@gmail.com'
        password = 'Usuario1234@'
    }
    Expect-Status 'POST /api/auth usuario valido' $userLogin @(200)
    if (-not $userLogin.Json.jwt -or -not $userLogin.Json.refreshToken) {
        throw 'El login usuario no regreso jwt y refreshToken.'
    }

    $badLogin = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth" -Body @{
        email = 'cuentadesoportea@gmail.com'
        password = 'incorrecta'
    }
    Expect-Status 'POST /api/auth invalido' $badLogin @(401)

    Write-Step 'Auth: refresh token valido, rotacion e invalido'
    $refresh = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/refresh" -Body @{
        refreshToken = $adminLogin.Json.refreshToken
    }
    Expect-Status 'POST /api/auth/refresh valido' $refresh @(200)
    if (-not $refresh.Json.jwt -or -not $refresh.Json.refreshToken) {
        throw 'El refresh no regreso jwt y refreshToken nuevos.'
    }

    $oldRefresh = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/refresh" -Body @{
        refreshToken = $adminLogin.Json.refreshToken
    }
    Expect-Status 'POST /api/auth/refresh token rotado' $oldRefresh @(401)

    $badRefresh = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/refresh" -Body @{
        refreshToken = 'token-invalido'
    }
    Expect-Status 'POST /api/auth/refresh invalido' $badRefresh @(401)

    $adminToken = $refresh.Json.jwt
    $userToken = $userLogin.Json.jwt

    $tiempoOk = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/auth/tiempo" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/auth/tiempo valido' $tiempoOk @(200)
    $tiempoNoAuth = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/auth/tiempo"
    Expect-Status 'GET /api/auth/tiempo sin token' $tiempoNoAuth @(401)

    Write-Step 'Categorias: GET/POST/PUT/DELETE valido e invalido'
    $categorias = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/categorias" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/categorias valido usuario' $categorias @(200)
    $categoriasNoAuth = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/categorias"
    Expect-Status 'GET /api/categorias sin token' $categoriasNoAuth @(401)

    $catInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/categorias" -Headers (AuthHeader $adminToken) -Body @{ nombre = '' }
    Expect-Status 'POST /api/categorias invalido' $catInvalid @(400)

    $catName = 'rubrica-cat-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $catCreate = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/categorias" -Headers (AuthHeader $adminToken) -Body @{ nombre = $catName }
    Expect-Status 'POST /api/categorias valido' $catCreate @(201)
    $createdCategoryId = $catCreate.Json.id

    $catGet = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/categorias/{id} valido' $catGet @(200)
    $catMissing = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/categorias/999999999" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/categorias/{id} inexistente' $catMissing @(404)

    $catUpdateInvalid = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers (AuthHeader $adminToken) -Body @{ nombre = '' }
    Expect-Status 'PUT /api/categorias/{id} invalido' $catUpdateInvalid @(400)
    $catUpdate = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers (AuthHeader $adminToken) -Body @{ nombre = "$catName-editada" }
    Expect-Status 'PUT /api/categorias/{id} valido' $catUpdate @(204)

    $catUserCreate = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/categorias" -Headers (AuthHeader $userToken) -Body @{ nombre = 'no-permitida' }
    Expect-Status 'POST /api/categorias usuario no autorizado' $catUserCreate @(401)

    Write-Step 'Archivos: upload, detalle, descarga, update y delete'
    $uploadFile = Join-Path $tempDir 'archivo-prueba.jpg'
    [byte[]]$jpegBytes = 0xFF, 0xD8, 0xFF, 0xD9
    [System.IO.File]::WriteAllBytes($uploadFile, $jpegBytes)

    $archivoInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/archivos" -Headers (AuthHeader $adminToken)
    Expect-Status 'POST /api/archivos sin archivo' $archivoInvalid @(400)
    $archivoCreate = Invoke-MultipartRequest -Method 'POST' -Url "$BackendUrl/api/archivos" -Token $adminToken -FilePath $uploadFile
    Expect-Status 'POST /api/archivos valido' $archivoCreate @(201)
    $createdArchivoId = $archivoCreate.Json.id

    $archivoDetalle = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/archivos/$createdArchivoId/detalle" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/archivos/{id}/detalle valido' $archivoDetalle @(200)
    $archivoDownload = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/archivos/$createdArchivoId"
    Expect-Status 'GET /api/archivos/{id} valido publico' $archivoDownload @(200)
    $archivoMissing = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/archivos/999999999"
    Expect-Status 'GET /api/archivos/{id} inexistente' $archivoMissing @(404)

    $archivoUpdate = Invoke-MultipartRequest -Method 'PUT' -Url "$BackendUrl/api/archivos/$createdArchivoId" -Token $adminToken -FilePath $uploadFile
    Expect-Status 'PUT /api/archivos/{id} valido' $archivoUpdate @(204)
    $archivoUpdateMissing = Invoke-MultipartRequest -Method 'PUT' -Url "$BackendUrl/api/archivos/999999999" -Token $adminToken -FilePath $uploadFile
    Expect-Status 'PUT /api/archivos/{id} inexistente' $archivoUpdateMissing @(404)

    Write-Step 'Productos: GET/POST/PUT/DELETE y relacion con categoria'
    $prodInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/productos" -Headers (AuthHeader $adminToken) -Body @{
        titulo = ''
        descripcion = ''
        precio = -5
    }
    Expect-Status 'POST /api/productos invalido' $prodInvalid @(400)

    $prodCreate = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/productos" -Headers (AuthHeader $adminToken) -Body @{
        titulo = 'rubrica-prod-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        descripcion = 'producto temporal de prueba'
        precio = 42.50
        archivoid = $createdArchivoId
    }
    Expect-Status 'POST /api/productos valido' $prodCreate @(201)
    $createdProductId = $prodCreate.Json.id

    $prodList = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/productos" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/productos valido' $prodList @(200)
    $prodNoAuth = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/productos"
    Expect-Status 'GET /api/productos sin token' $prodNoAuth @(401)
    $prodGet = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/productos/$createdProductId" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/productos/{id} valido' $prodGet @(200)
    $prodMissing = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/productos/999999999" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/productos/{id} inexistente' $prodMissing @(404)

    $prodUpdateInvalid = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/productos/$createdProductId" -Headers (AuthHeader $adminToken) -Body @{
        titulo = ''
        descripcion = ''
        precio = 'no-numero'
    }
    Expect-Status 'PUT /api/productos/{id} invalido' $prodUpdateInvalid @(400)
    $prodUpdate = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/productos/$createdProductId" -Headers (AuthHeader $adminToken) -Body @{
        titulo = 'rubrica-prod-editado'
        descripcion = 'producto temporal editado'
        precio = 43.75
        archivoid = $createdArchivoId
    }
    Expect-Status 'PUT /api/productos/{id} valido' $prodUpdate @(204)

    $prodCat = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/productos/$createdProductId/categoria" -Headers (AuthHeader $adminToken) -Body @{
        categoriaid = $createdCategoryId
    }
    Expect-Status 'POST /api/productos/{id}/categoria valido' $prodCat @(204)
    $prodCatInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/productos/$createdProductId/categoria" -Headers (AuthHeader $adminToken) -Body @{
        categoriaid = 999999999
    }
    Expect-Status 'POST /api/productos/{id}/categoria invalido' $prodCatInvalid @(404)

    $prodCatDelete = Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/productos/$createdProductId/categoria/$createdCategoryId" -Headers (AuthHeader $adminToken)
    Expect-Status 'DELETE /api/productos/{id}/categoria/{id} valido' $prodCatDelete @(204)
    $prodCatDeleteInvalid = Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/productos/$createdProductId/categoria/999999999" -Headers (AuthHeader $adminToken)
    Expect-Status 'DELETE /api/productos/{id}/categoria/{id} invalido' $prodCatDeleteInvalid @(404)

    Write-Step 'Usuarios y roles: acceso autorizado e invalido'
    $rolesOk = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/roles" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/roles admin valido' $rolesOk @(200)
    $rolesUser = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/roles" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/roles usuario no autorizado' $rolesUser @(401)

    $usuariosOk = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/usuarios" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/usuarios admin valido' $usuariosOk @(200)
    $usuariosUser = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/usuarios" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/usuarios usuario no autorizado' $usuariosUser @(401)
    $usuarioOk = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/usuarios/cuentadesoportec@gmail.com" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/usuarios/{email} valido' $usuarioOk @(200)
    $usuarioMissing = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/usuarios/noexiste@example.local" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/usuarios/{email} inexistente' $usuarioMissing @(404)

    $usuarioUpdateInvalid = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/usuarios/cuentadesoportec@gmail.com" -Headers (AuthHeader $adminToken) -Body @{
        nombre = $usuarioOk.Json.nombre
        rol = 'RolInexistente'
    }
    Expect-Status 'PUT /api/usuarios/{email} invalido' $usuarioUpdateInvalid @(400)
    $usuarioUpdate = Invoke-JsonRequest -Method 'PUT' -Url "$BackendUrl/api/usuarios/cuentadesoportec@gmail.com" -Headers (AuthHeader $adminToken) -Body @{
        nombre = $usuarioOk.Json.nombre
        rol = 'Usuario'
    }
    Expect-Status 'PUT /api/usuarios/{email} valido' $usuarioUpdate @(204)

    $usuarioCreateInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/usuarios" -Headers (AuthHeader $adminToken) -Body @{
        nombre = ''
        apellido = ''
        email = 'correo-invalido'
        password = '123'
        confirmPassword = '456'
        rol = 'Administrador'
    }
    Expect-Status 'POST /api/usuarios invalido' $usuarioCreateInvalid @(400)
    $usuarioVerifyInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/usuarios/verificar" -Headers (AuthHeader $adminToken) -Body @{
        email = 'pendiente-inexistente@example.local'
        codigo = '00000'
    }
    Expect-Status 'POST /api/usuarios/verificar invalido' $usuarioVerifyInvalid @(404)
    $usuarioDeleteMissing = Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/usuarios/noexiste@example.local" -Headers (AuthHeader $adminToken)
    Expect-Status 'DELETE /api/usuarios/{email} inexistente' $usuarioDeleteMissing @(404)

    Write-Step 'Registro publico: validacion invalida sin cliente'
    $registroInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/registro" -Body @{
        nombre = ''
        apellido = ''
        email = 'correo-invalido'
        password = '123'
        confirmPassword = '456'
    }
    Expect-Status 'POST /api/auth/registro invalido' $registroInvalid @(400)
    $registroVerifyInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/registro/verificar" -Body @{
        email = 'pendiente-inexistente@example.local'
        codigo = '00000'
    }
    Expect-Status 'POST /api/auth/registro/verificar invalido' $registroVerifyInvalid @(404)

    Write-Step 'Bitacora y compra: autorizado e invalido'
    $bitacoraOk = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/bitacora" -Headers (AuthHeader $adminToken)
    Expect-Status 'GET /api/bitacora admin valido' $bitacoraOk @(200)
    $bitacoraUser = Invoke-JsonRequest -Method 'GET' -Url "$BackendUrl/api/bitacora" -Headers (AuthHeader $userToken)
    Expect-Status 'GET /api/bitacora usuario no autorizado' $bitacoraUser @(401)

    $compraInvalid = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/bitacora/compra" -Headers (AuthHeader $userToken) -Body @{
        articulos = @()
        totalCompra = -1
    }
    Expect-Status 'POST /api/bitacora/compra invalido' $compraInvalid @(400)
    $compraOk = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/bitacora/compra" -Headers (AuthHeader $userToken) -Body @{
        articulos = @(@{
            productoId = $createdProductId
            cantidad = 1
            subtotal = 43.75
        })
        totalCompra = 43.75
    }
    Expect-Status 'POST /api/bitacora/compra valido' $compraOk @(204)

    $logoutBitacora = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/bitacora/logout" -Headers (AuthHeader $userToken)
    Expect-Status 'POST /api/bitacora/logout valido' $logoutBitacora @(204)
    $logoutBitacoraNoAuth = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/bitacora/logout"
    Expect-Status 'POST /api/bitacora/logout sin token' $logoutBitacoraNoAuth @(401)

    $authLogout = Invoke-JsonRequest -Method 'POST' -Url "$BackendUrl/api/auth/logout" -Body @{
        refreshToken = $userLogin.Json.refreshToken
    }
    Expect-Status 'POST /api/auth/logout refresh valido' $authLogout @(204)

    Write-Host ''
    $results | Format-Table -AutoSize
    Write-Host ''
    Write-Host "API endpoint tests passed: $($results.Count) checks."
}
catch {
    Write-Host ''
    $results | Format-Table -AutoSize
    Write-Error $_
    exit 1
}
finally {
    try {
        if ($adminToken) {
            if ($createdProductId) {
                Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/productos/$createdProductId" -Headers (AuthHeader $adminToken) | Out-Null
            }
            if ($createdCategoryId) {
                Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/categorias/$createdCategoryId" -Headers (AuthHeader $adminToken) | Out-Null
            }
            if ($createdArchivoId) {
                Invoke-JsonRequest -Method 'DELETE' -Url "$BackendUrl/api/archivos/$createdArchivoId" -Headers (AuthHeader $adminToken) | Out-Null
            }
        }
    }
    catch {
    }

    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force
    }
}
