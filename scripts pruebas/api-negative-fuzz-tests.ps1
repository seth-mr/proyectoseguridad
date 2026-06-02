[CmdletBinding()]
param(
    [string]$BackendUrl = 'https://127.0.0.1:3443'
)

$ErrorActionPreference = 'Stop'
$tempDir = Join-Path $env:TEMP ("proyecto-seguridad-fuzz-" + [guid]::NewGuid().ToString('N'))
$results = New-Object System.Collections.Generic.List[object]
$createdCategoryId = $null
$createdProductId = $null
$createdArchivoId = $null

function Write-Step {
    param([string]$Message)
    Write-Host "[fuzz] $Message"
}

function Convert-RawResponse {
    param(
        [int]$StatusCode,
        [string]$Raw,
        [string]$ErrorText = ''
    )

    $json = $null
    if ($Raw) {
        try { $json = $Raw | ConvertFrom-Json }
        catch { $json = $null }
    }

    [pscustomobject]@{
        StatusCode = $StatusCode
        Raw        = $Raw
        Json       = $json
        ErrorText  = $ErrorText
    }
}

function Invoke-ApiRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        [hashtable]$Headers,
        $Body,
        [string]$RawBody,
        [switch]$UseRawBody,
        [string]$ContentType = 'application/json'
    )

    $bodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.response.txt')
    $curlArgs = @(
        '-k',
        '-s',
        '-S',
        '--max-time', '20',
        '--connect-timeout', '5',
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

    if ($UseRawBody) {
        $requestBodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.raw')
        Set-Content -Path $requestBodyFile -Value $RawBody -Encoding UTF8
        if ($ContentType) {
            $curlArgs += @('-H', "Content-Type: $ContentType")
        }
        $curlArgs += @('--data-binary', "@$requestBodyFile")
    }
    elseif ($PSBoundParameters.ContainsKey('Body')) {
        $requestBodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.json')
        $Body | ConvertTo-Json -Depth 30 -Compress | Set-Content -Path $requestBodyFile -Encoding UTF8
        $curlArgs += @('-H', 'Content-Type: application/json', '--data-binary', "@$requestBodyFile")
    }

    $url = if ($Path.StartsWith('http')) { $Path } else { "$BackendUrl$Path" }
    $curlArgs += $url

    $output = & curl.exe @curlArgs 2>&1
    $errorText = ''
    if ($LASTEXITCODE -ne 0) {
        $errorText = ($output | Out-String).Trim()
        return Convert-RawResponse 0 '' $errorText
    }

    $statusText = ($output | Select-Object -Last 1).ToString()
    $raw = ''
    if (Test-Path $bodyFile) {
        $raw = Get-Content $bodyFile -Raw
    }

    return Convert-RawResponse ([int]$statusText) $raw $errorText
}

function Invoke-UploadRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        [hashtable]$Headers,
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string]$MimeType = 'image/jpeg'
    )

    $bodyFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.response.txt')
    $curlArgs = @(
        '-k',
        '-s',
        '-S',
        '--max-time', '20',
        '--connect-timeout', '5',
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

    $curlArgs += @('-F', "file=@$FilePath;type=$MimeType", "$BackendUrl$Path")
    $output = & curl.exe @curlArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        return Convert-RawResponse 0 '' (($output | Out-String).Trim())
    }

    $raw = ''
    if (Test-Path $bodyFile) {
        $raw = Get-Content $bodyFile -Raw
    }

    return Convert-RawResponse ([int](($output | Select-Object -Last 1).ToString())) $raw ''
}

function Add-Result {
    param(
        [string]$Name,
        $Response,
        [bool]$ShouldReject = $true
    )

    $result = 'OK'
    if ($Response.StatusCode -eq 0 -or $Response.StatusCode -ge 500) {
        $result = 'FAIL'
    }
    elseif ($ShouldReject -and $Response.StatusCode -ge 200 -and $Response.StatusCode -lt 300) {
        $result = 'WARN_ACCEPTED'
    }

    $snippet = ''
    if ($Response.ErrorText) {
        $snippet = $Response.ErrorText
    }
    elseif ($Response.Raw) {
        $snippet = ($Response.Raw -replace '\s+', ' ')
        if ($snippet.Length -gt 160) { $snippet = $snippet.Substring(0, 160) }
    }

    $results.Add([pscustomobject]@{
        Result = $result
        Status = $Response.StatusCode
        Test = $Name
        Snippet = $snippet
    }) | Out-Null
}

function Test-Request {
    param(
        [string]$Name,
        [string]$Method,
        [string]$Path,
        [hashtable]$Headers,
        $Body,
        [string]$RawBody,
        [switch]$UseRawBody,
        [bool]$ShouldReject = $true
    )

    if ($UseRawBody) {
        $response = Invoke-ApiRequest -Method $Method -Path $Path -Headers $Headers -RawBody $RawBody -UseRawBody
    }
    elseif ($PSBoundParameters.ContainsKey('Body')) {
        $response = Invoke-ApiRequest -Method $Method -Path $Path -Headers $Headers -Body $Body
    }
    else {
        $response = Invoke-ApiRequest -Method $Method -Path $Path -Headers $Headers
    }

    Add-Result $Name $response $ShouldReject
    return $response
}

function AuthHeader {
    param([string]$Token)
    @{ Authorization = "Bearer $Token" }
}

function Encode-Path {
    param([string]$Value)
    [uri]::EscapeDataString($Value)
}

function Run-Body-Fuzz {
    param(
        [string]$Prefix,
        [string]$Method,
        [string]$Path,
        [hashtable]$Headers,
        [array]$Bodies
    )

    Test-Request "$Prefix sin body" $Method $Path $Headers | Out-Null
    Test-Request "$Prefix JSON roto" $Method $Path $Headers -RawBody '{"x":' -UseRawBody | Out-Null
    Test-Request "$Prefix null" $Method $Path $Headers -RawBody 'null' -UseRawBody | Out-Null
    Test-Request "$Prefix array" $Method $Path $Headers -RawBody '[]' -UseRawBody | Out-Null
    Test-Request "$Prefix string" $Method $Path $Headers -RawBody '"texto"' -UseRawBody | Out-Null

    foreach ($case in $Bodies) {
        Test-Request "$Prefix $($case.Name)" $Method $Path $Headers -Body $case.Body | Out-Null
    }
}

try {
    New-Item -ItemType Directory -Path $tempDir | Out-Null

    Write-Step 'Autenticando y preparando recursos temporales'
    $adminLogin = Invoke-ApiRequest -Method POST -Path '/api/auth' -Body @{
        email = 'cuentadesoportea@gmail.com'
        password = 'Administrador1234@'
    }
    if ($adminLogin.StatusCode -ne 200 -or -not $adminLogin.Json.jwt) {
        throw "No pude autenticar admin para fuzz. Status: $($adminLogin.StatusCode)"
    }
    $adminToken = $adminLogin.Json.jwt
    $adminHeaders = AuthHeader $adminToken

    $userLogin = Invoke-ApiRequest -Method POST -Path '/api/auth' -Body @{
        email = 'cuentadesoportec@gmail.com'
        password = 'Usuario1234@'
    }
    if ($userLogin.StatusCode -ne 200 -or -not $userLogin.Json.jwt) {
        throw "No pude autenticar usuario para fuzz. Status: $($userLogin.StatusCode)"
    }
    $userToken = $userLogin.Json.jwt
    $userHeaders = AuthHeader $userToken

    $cat = Invoke-ApiRequest -Method POST -Path '/api/categorias' -Headers $adminHeaders -Body @{ nombre = 'fuzz-cat-' + [guid]::NewGuid().ToString('N').Substring(0, 8) }
    if ($cat.StatusCode -eq 201) { $createdCategoryId = $cat.Json.id }

    $jpgPath = Join-Path $tempDir 'fuzz-ok.jpg'
    [byte[]]$jpegBytes = 0xFF, 0xD8, 0xFF, 0xD9
    [System.IO.File]::WriteAllBytes($jpgPath, $jpegBytes)

    $txtPath = Join-Path $tempDir 'fuzz-bad.txt'
    Set-Content -Path $txtPath -Value 'no soy jpg' -Encoding UTF8

    $file = Invoke-UploadRequest -Method POST -Path '/api/archivos' -Headers $adminHeaders -FilePath $jpgPath
    if ($file.StatusCode -eq 201) { $createdArchivoId = $file.Json.id }

    $prod = Invoke-ApiRequest -Method POST -Path '/api/productos' -Headers $adminHeaders -Body @{
        titulo = 'fuzz-prod-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        descripcion = 'producto temporal fuzz'
        precio = 12.34
        archivoid = $createdArchivoId
    }
    if ($prod.StatusCode -eq 201) { $createdProductId = $prod.Json.id }

    $long = 'A' * 300
    $veryLong = 'B' * 5000
    $sql = "' OR '1'='1"
    $xss = '<script>alert(1)</script>'
    $pathIds = @('abc', '-1', '0', '999999999999999999999999', (Encode-Path $sql), (Encode-Path '../../etc/passwd'))

    Write-Step 'Fuzz de autenticacion y tokens'
    $badAuthHeaders = @(
        @{ Name = 'Bearer vacio'; Headers = @{ Authorization = 'Bearer' } },
        @{ Name = 'Bearer espacio'; Headers = @{ Authorization = 'Bearer ' } },
        @{ Name = 'JWT basura'; Headers = @{ Authorization = 'Bearer no-es-jwt' } },
        @{ Name = 'JWT gigante'; Headers = @{ Authorization = ('Bearer ' + ('x' * 5000)) } },
        @{ Name = 'Basic auth'; Headers = @{ Authorization = 'Basic abc123' } }
    )
    foreach ($case in $badAuthHeaders) {
        Test-Request "auth header $($case.Name)" GET '/api/categorias' $case.Headers | Out-Null
    }

    $loginBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'faltan campos'; Body = @{ email = 'cuentadesoportea@gmail.com' } },
        @{ Name = 'email invalido'; Body = @{ email = 'no-correo'; password = 'Administrador1234@' } },
        @{ Name = 'password numerico'; Body = @{ email = 'cuentadesoportea@gmail.com'; password = 12345 } },
        @{ Name = 'email objeto'; Body = @{ email = @{ x = 1 }; password = 'x' } },
        @{ Name = 'inyeccion sql'; Body = @{ email = $sql; password = $sql } },
        @{ Name = 'xss'; Body = @{ email = $xss; password = $xss } },
        @{ Name = 'email largo'; Body = @{ email = "$long@example.com"; password = 'x' } }
    )
    Run-Body-Fuzz 'POST /api/auth' POST '/api/auth' $null $loginBodies

    Run-Body-Fuzz 'POST /api/auth/refresh' POST '/api/auth/refresh' $null @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'token vacio'; Body = @{ refreshToken = '' } },
        @{ Name = 'token basura'; Body = @{ refreshToken = 'abc.def.ghi' } },
        @{ Name = 'token objeto'; Body = @{ refreshToken = @{ x = 1 } } },
        @{ Name = 'token gigante'; Body = @{ refreshToken = $veryLong } }
    )

    Test-Request 'POST /api/auth/logout sin body' POST '/api/auth/logout' $null -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout JSON roto' POST '/api/auth/logout' $null -RawBody '{"x":' -UseRawBody | Out-Null
    Test-Request 'POST /api/auth/logout null' POST '/api/auth/logout' $null -RawBody 'null' -UseRawBody -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout array' POST '/api/auth/logout' $null -RawBody '[]' -UseRawBody -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout string' POST '/api/auth/logout' $null -RawBody '"texto"' -UseRawBody -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout objeto vacio' POST '/api/auth/logout' $null -Body @{} -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout token objeto' POST '/api/auth/logout' $null -Body @{ refreshToken = @{ x = 1 } } -ShouldReject:$false | Out-Null
    Test-Request 'POST /api/auth/logout token gigante' POST '/api/auth/logout' $null -Body @{ refreshToken = $veryLong } -ShouldReject:$false | Out-Null

    Write-Step 'Fuzz de registro publico y admin'
    $registroBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'email invalido'; Body = @{ nombre = 'A'; apellido = 'B'; email = 'mal'; password = '123456'; confirmPassword = '123456' } },
        @{ Name = 'password corto'; Body = @{ nombre = 'A'; apellido = 'B'; email = 'fuzz@example.local'; password = '123'; confirmPassword = '123' } },
        @{ Name = 'confirmacion distinta'; Body = @{ nombre = 'A'; apellido = 'B'; email = 'fuzz@example.local'; password = '123456'; confirmPassword = '654321' } },
        @{ Name = 'nombre arreglo'; Body = @{ nombre = @('A'); apellido = 'B'; email = 'fuzz@example.local'; password = '123456'; confirmPassword = '123456' } },
        @{ Name = 'campos largos'; Body = @{ nombre = $long; apellido = $long; email = "$long@example.local"; password = '123456'; confirmPassword = '123456' } },
        @{ Name = 'xss'; Body = @{ nombre = $xss; apellido = $xss; email = 'xss@example.local'; password = '123456'; confirmPassword = '123456' } },
        @{ Name = 'duplicado'; Body = @{ nombre = 'Soporte'; apellido = 'Usuario'; email = 'cuentadesoportec@gmail.com'; password = 'Usuario1234@'; confirmPassword = 'Usuario1234@' } }
    )
    Run-Body-Fuzz 'POST /api/auth/registro' POST '/api/auth/registro' $null $registroBodies

    $verifyBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'codigo corto'; Body = @{ email = 'nadie@example.local'; codigo = '123' } },
        @{ Name = 'codigo letras'; Body = @{ email = 'nadie@example.local'; codigo = 'abcde' } },
        @{ Name = 'email objeto'; Body = @{ email = @{ x = 1 }; codigo = '12345' } },
        @{ Name = 'codigo objeto'; Body = @{ email = 'nadie@example.local'; codigo = @{ x = 1 } } }
    )
    Run-Body-Fuzz 'POST /api/auth/registro/verificar' POST '/api/auth/registro/verificar' $null $verifyBodies
    Run-Body-Fuzz 'POST /api/usuarios' POST '/api/usuarios' $adminHeaders ($registroBodies + @(
        @{ Name = 'rol inexistente'; Body = @{ nombre = 'A'; apellido = 'B'; email = 'rolbad@example.local'; password = '123456'; confirmPassword = '123456'; rol = 'NoExiste' } },
        @{ Name = 'rol objeto'; Body = @{ nombre = 'A'; apellido = 'B'; email = 'rolobj@example.local'; password = '123456'; confirmPassword = '123456'; rol = @{ x = 1 } } }
    ))
    Run-Body-Fuzz 'POST /api/usuarios/verificar' POST '/api/usuarios/verificar' $adminHeaders $verifyBodies

    Write-Step 'Fuzz de endpoints protegidos e IDs'
    foreach ($headersCase in @(
        @{ Name = 'sin token'; Headers = $null },
        @{ Name = 'usuario'; Headers = $userHeaders },
        @{ Name = 'admin'; Headers = $adminHeaders }
    )) {
        Test-Request "GET /api/roles $($headersCase.Name)" GET '/api/roles' $headersCase.Headers -ShouldReject:($headersCase.Name -ne 'admin') | Out-Null
        Test-Request "GET /api/usuarios $($headersCase.Name)" GET '/api/usuarios' $headersCase.Headers -ShouldReject:($headersCase.Name -ne 'admin') | Out-Null
        Test-Request "GET /api/bitacora $($headersCase.Name)" GET '/api/bitacora' $headersCase.Headers -ShouldReject:($headersCase.Name -ne 'admin') | Out-Null
    }

    foreach ($id in $pathIds) {
        Test-Request "GET categoria id $id" GET "/api/categorias/$id" $userHeaders | Out-Null
        Test-Request "DELETE categoria id $id" DELETE "/api/categorias/$id" $adminHeaders | Out-Null
        Test-Request "GET producto id $id" GET "/api/productos/$id" $userHeaders | Out-Null
        Test-Request "DELETE producto id $id" DELETE "/api/productos/$id" $adminHeaders | Out-Null
        Test-Request "GET archivo id $id" GET "/api/archivos/$id" $null | Out-Null
        Test-Request "GET archivo detalle id $id" GET "/api/archivos/$id/detalle" $adminHeaders | Out-Null
        Test-Request "DELETE archivo id $id" DELETE "/api/archivos/$id" $adminHeaders | Out-Null
    }

    foreach ($email in @('noexiste@example.local', (Encode-Path $sql), (Encode-Path $xss), ('a' * 100))) {
        Test-Request "GET usuario email $email" GET "/api/usuarios/$email" $adminHeaders | Out-Null
        Test-Request "DELETE usuario email $email" DELETE "/api/usuarios/$email" $adminHeaders | Out-Null
    }

    Write-Step 'Fuzz de categorias y productos'
    $categoriaBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'nombre vacio'; Body = @{ nombre = '' } },
        @{ Name = 'nombre espacios'; Body = @{ nombre = '   ' } },
        @{ Name = 'nombre null'; Body = @{ nombre = $null } },
        @{ Name = 'nombre numero'; Body = @{ nombre = 123 } },
        @{ Name = 'nombre arreglo'; Body = @{ nombre = @('a') } },
        @{ Name = 'nombre objeto'; Body = @{ nombre = @{ x = 1 } } },
        @{ Name = 'nombre largo'; Body = @{ nombre = $long } },
        @{ Name = 'sql'; Body = @{ nombre = $sql } },
        @{ Name = 'xss'; Body = @{ nombre = $xss } },
        @{ Name = 'extra protegida'; Body = @{ nombre = 'fuzz-extra'; protegida = $true } }
    )
    Run-Body-Fuzz 'POST /api/categorias' POST '/api/categorias' $adminHeaders $categoriaBodies
    if ($createdCategoryId) {
        Run-Body-Fuzz 'PUT /api/categorias/{id}' PUT "/api/categorias/$createdCategoryId" $adminHeaders $categoriaBodies
    }

    $productoBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'titulo vacio'; Body = @{ titulo = ''; descripcion = 'x'; precio = 1 } },
        @{ Name = 'descripcion vacia'; Body = @{ titulo = 'x'; descripcion = ''; precio = 1 } },
        @{ Name = 'precio cero'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = 0 } },
        @{ Name = 'precio negativo'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = -1 } },
        @{ Name = 'precio texto'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = 'abc' } },
        @{ Name = 'precio objeto'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = @{ x = 1 } } },
        @{ Name = 'precio muchos decimales'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = '1.999' } },
        @{ Name = 'precio demasiado alto'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = '100000000.00' } },
        @{ Name = 'titulo largo'; Body = @{ titulo = $long; descripcion = 'x'; precio = 1 } },
        @{ Name = 'descripcion larga'; Body = @{ titulo = 'x'; descripcion = $veryLong; precio = 1 } },
        @{ Name = 'archivo negativo'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = 1; archivoid = -1 } },
        @{ Name = 'archivo objeto'; Body = @{ titulo = 'x'; descripcion = 'x'; precio = 1; archivoid = @{ x = 1 } } },
        @{ Name = 'sql/xss'; Body = @{ titulo = $sql; descripcion = $xss; precio = 1 } }
    )
    Run-Body-Fuzz 'POST /api/productos' POST '/api/productos' $adminHeaders $productoBodies
    if ($createdProductId) {
        Run-Body-Fuzz 'PUT /api/productos/{id}' PUT "/api/productos/$createdProductId" $adminHeaders $productoBodies
        foreach ($body in @(
            @{ categoriaid = $null },
            @{ categoriaid = '' },
            @{ categoriaid = -1 },
            @{ categoriaid = 'abc' },
            @{ categoriaid = @{ x = 1 } },
            @{ categoriaid = 999999999 }
        )) {
            Test-Request 'POST producto/categoria body invalido' POST "/api/productos/$createdProductId/categoria" $adminHeaders -Body $body | Out-Null
        }
        foreach ($id in $pathIds) {
            Test-Request "POST producto id invalido categoria $id" POST "/api/productos/$id/categoria" $adminHeaders -Body @{ categoriaid = $createdCategoryId } | Out-Null
            Test-Request "DELETE producto/categoria ids invalidos $id" DELETE "/api/productos/$id/categoria/$id" $adminHeaders | Out-Null
        }
    }

    foreach ($q in @($sql, $xss, $veryLong)) {
        Test-Request "GET productos search $(($q -replace '\\s+', ' ').Substring(0, [Math]::Min(20, $q.Length)))" GET ("/api/productos?s=" + (Encode-Path $q)) $userHeaders -ShouldReject:$false | Out-Null
    }

    Write-Step 'Fuzz de archivos'
    Test-Request 'POST /api/archivos sin token sin archivo' POST '/api/archivos' $null | Out-Null
    Add-Result 'POST /api/archivos txt invalido' (Invoke-UploadRequest -Method POST -Path '/api/archivos' -Headers $adminHeaders -FilePath $txtPath -MimeType 'text/plain') $true
    Add-Result 'POST /api/archivos jpg sin token' (Invoke-UploadRequest -Method POST -Path '/api/archivos' -Headers $null -FilePath $jpgPath -MimeType 'image/jpeg') $true
    if ($createdArchivoId) {
        Add-Result 'PUT /api/archivos txt invalido' (Invoke-UploadRequest -Method PUT -Path "/api/archivos/$createdArchivoId" -Headers $adminHeaders -FilePath $txtPath -MimeType 'text/plain') $true
        foreach ($id in $pathIds) {
            Add-Result "PUT /api/archivos id invalido $id" (Invoke-UploadRequest -Method PUT -Path "/api/archivos/$id" -Headers $adminHeaders -FilePath $jpgPath -MimeType 'image/jpeg') $true
        }
    }

    Write-Step 'Fuzz de usuarios update y compra'
    Run-Body-Fuzz 'PUT /api/usuarios/noexiste' PUT '/api/usuarios/noexiste@example.local' $adminHeaders @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'rol vacio'; Body = @{ rol = '' } },
        @{ Name = 'rol objeto'; Body = @{ rol = @{ x = 1 } } },
        @{ Name = 'rol largo'; Body = @{ rol = $long } },
        @{ Name = 'rol sql'; Body = @{ rol = $sql } }
    )

    $compraBodies = @(
        @{ Name = 'objeto vacio'; Body = @{} },
        @{ Name = 'articulos no array'; Body = @{ articulos = 'x'; totalCompra = 1 } },
        @{ Name = 'articulos vacio'; Body = @{ articulos = @(); totalCompra = 0 } },
        @{ Name = 'total texto'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 1; subtotal = 12.34 }); totalCompra = 'abc' } },
        @{ Name = 'total negativo'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 1; subtotal = 12.34 }); totalCompra = -1 } },
        @{ Name = 'producto string'; Body = @{ articulos = @(@{ productoId = 'abc'; cantidad = 1; subtotal = 12.34 }); totalCompra = 12.34 } },
        @{ Name = 'producto inexistente'; Body = @{ articulos = @(@{ productoId = 999999999; cantidad = 1; subtotal = 12.34 }); totalCompra = 12.34 } },
        @{ Name = 'cantidad cero'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 0; subtotal = 0 }); totalCompra = 0 } },
        @{ Name = 'cantidad decimal'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 1.5; subtotal = 18.51 }); totalCompra = 18.51 } },
        @{ Name = 'subtotal mismatch'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 1; subtotal = 1 }); totalCompra = 1 } },
        @{ Name = 'total mismatch'; Body = @{ articulos = @(@{ productoId = $createdProductId; cantidad = 1; subtotal = 12.34 }); totalCompra = 1 } },
        @{ Name = 'item null'; Body = @{ articulos = @($null); totalCompra = 1 } },
        @{ Name = 'item objeto raro'; Body = @{ articulos = @(@{ productoId = @{ x = 1 }; cantidad = @{ y = 2 }; subtotal = @{ z = 3 } }); totalCompra = 1 } }
    )
    Run-Body-Fuzz 'POST /api/bitacora/compra' POST '/api/bitacora/compra' $userHeaders $compraBodies
    Test-Request 'POST /api/bitacora/logout sin body usuario' POST '/api/bitacora/logout' $userHeaders -ShouldReject:$false | Out-Null

    Write-Step 'Rutas inexistentes y metodos inesperados'
    Test-Request 'GET ruta inexistente' GET '/api/noexiste' $null | Out-Null
    Test-Request 'POST ruta inexistente' POST '/api/noexiste' $adminHeaders -Body @{ x = 1 } | Out-Null
    Test-Request 'PATCH categorias metodo inesperado' PATCH '/api/categorias' $adminHeaders -Body @{ nombre = 'x' } | Out-Null
    Test-Request 'DELETE auth metodo inesperado' DELETE '/api/auth' $adminHeaders | Out-Null

    $failures = @($results | Where-Object { $_.Result -eq 'FAIL' })
    $warnings = @($results | Where-Object { $_.Result -eq 'WARN_ACCEPTED' })

    Write-Host ''
    $results | Group-Object Result | Select-Object Name, Count | Format-Table -AutoSize
    Write-Host ''

    if ($failures.Count -gt 0) {
        Write-Host 'FALLAS:'
        $failures | Format-Table -AutoSize
        throw "Se detectaron $($failures.Count) requests que tronaron con 5xx/curl."
    }

    if ($warnings.Count -gt 0) {
        Write-Host 'WARN_ACCEPTED: invalidos aceptados con 2xx, revisar si se quiere endurecer:'
        $warnings | Format-Table -AutoSize
    }

    Write-Host "Negative/fuzz tests completed: $($results.Count) requests, 0 hard crashes."
}
catch {
    Write-Host ''
    if ($results.Count -gt 0) {
        $results | Group-Object Result | Select-Object Name, Count | Format-Table -AutoSize
    }
    Write-Error $_
    exit 1
}
finally {
    try {
        if ($adminHeaders) {
            if ($createdProductId) { Invoke-ApiRequest -Method DELETE -Path "/api/productos/$createdProductId" -Headers $adminHeaders | Out-Null }
            if ($createdCategoryId) { Invoke-ApiRequest -Method DELETE -Path "/api/categorias/$createdCategoryId" -Headers $adminHeaders | Out-Null }
            if ($createdArchivoId) { Invoke-ApiRequest -Method DELETE -Path "/api/archivos/$createdArchivoId" -Headers $adminHeaders | Out-Null }
        }
    }
    catch {
    }

    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force
    }
}
