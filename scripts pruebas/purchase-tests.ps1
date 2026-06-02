[CmdletBinding()]
param(
    [string]$BackendUrl = 'https://127.0.0.1:3443',
    [string]$AdminEmail = 'cuentadesoportea@gmail.com',
    [string]$AdminPassword = 'Administrador1234@',
    [string]$UserEmail = 'cuentadesoportec@gmail.com',
    [string]$UserPassword = 'Usuario1234@',
    [switch]$SkipCleanup
)

$ErrorActionPreference = 'Stop'
$tempDir = Join-Path $env:TEMP ("proyecto-seguridad-purchase-" + [guid]::NewGuid().ToString('N'))
$results = New-Object System.Collections.Generic.List[object]
$createdBitacoraIds = New-Object System.Collections.Generic.List[int]

New-Item -ItemType Directory -Path $tempDir | Out-Null

function Write-Step {
    param([string]$Message)
    Write-Host "[purchase-test] $Message"
}

function Invoke-ApiRequest {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        [hashtable]$Headers,
        $Body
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

    if ($PSBoundParameters.ContainsKey('Body')) {
        $requestFile = Join-Path $tempDir ([guid]::NewGuid().ToString('N') + '.request.json')
        $Body | ConvertTo-Json -Depth 20 -Compress | Set-Content -Path $requestFile -Encoding UTF8
        $curlArgs += @('-H', 'Content-Type: application/json', '--data-binary', "@$requestFile")
    }

    $curlArgs += "$BackendUrl$Path"
    $statusText = & curl.exe @curlArgs
    if ($LASTEXITCODE -ne 0) {
        throw "curl fallo con codigo $LASTEXITCODE al llamar $Method $Path"
    }

    $raw = if (Test-Path $bodyFile) { Get-Content $bodyFile -Raw } else { '' }
    $json = $null
    if ($raw) {
        try { $json = $raw | ConvertFrom-Json }
        catch { $json = $null }
    }

    [pscustomobject]@{
        StatusCode = [int]$statusText
        Raw        = $raw
        Json       = $json
    }
}

function AuthHeader {
    param([Parameter(Mandatory = $true)][string]$Token)
    @{ Authorization = "Bearer $Token" }
}

function Add-Result {
    param(
        [string]$Test,
        [string]$Expected,
        [string]$Actual,
        [bool]$Ok,
        [string]$Details = ''
    )

    $results.Add([pscustomobject]@{
        Test     = $Test
        Expected = $Expected
        Actual   = $Actual
        Result   = if ($Ok) { 'OK' } else { 'FAIL' }
        Details  = $Details
    }) | Out-Null

    if (-not $Ok) {
        throw "$Test fallo. Esperado: $Expected. Actual: $Actual. $Details"
    }
}

function Get-Bitacora {
    param([hashtable]$AdminHeaders)

    $response = Invoke-ApiRequest -Method GET -Path '/api/bitacora' -Headers $AdminHeaders
    Add-Result 'GET /api/bitacora admin' '200' "$($response.StatusCode)" ($response.StatusCode -eq 200) $response.Raw
    return @($response.Json)
}

function Get-NewBitacoraEntries {
    param(
        [array]$Before,
        [array]$After,
        [string[]]$Actions
    )

    $beforeIds = @($Before | ForEach-Object { [int]$_.bitacoraId })
    return @($After | Where-Object {
        $Actions -contains $_.accion -and $beforeIds -notcontains [int]$_.bitacoraId
    } | Sort-Object bitacoraId)
}

function Add-CreatedBitacoraIds {
    param([array]$Entries)

    foreach ($entry in $Entries) {
        $createdBitacoraIds.Add([int]$entry.bitacoraId) | Out-Null
    }
}

function New-CompraBody {
    param(
        [int]$ProductoId,
        [decimal]$Precio,
        [int]$Cantidad = 1,
        [decimal]$SubtotalOverride,
        [decimal]$TotalOverride
    )

    $subtotal = [math]::Round(($Precio * $Cantidad), 2)
    if ($PSBoundParameters.ContainsKey('SubtotalOverride')) {
        $subtotal = $SubtotalOverride
    }

    $total = $subtotal
    if ($PSBoundParameters.ContainsKey('TotalOverride')) {
        $total = $TotalOverride
    }

    @{
        articulos   = @(@{
            productoId = $ProductoId
            cantidad   = $Cantidad
            subtotal   = $subtotal
        })
        totalCompra = $total
    }
}

function Invoke-PurchaseCase {
    param(
        [string]$Name,
        [hashtable]$Headers,
        $Body,
        [int[]]$ExpectedStatus,
        [hashtable]$AdminHeaders,
        [string[]]$ExpectedNewActions,
        [int]$ExpectedNewCount
    )

    $before = Get-Bitacora -AdminHeaders $AdminHeaders
    $response = Invoke-ApiRequest -Method POST -Path '/api/bitacora/compra' -Headers $Headers -Body $Body
    $statusOk = $ExpectedStatus -contains $response.StatusCode
    Add-Result $Name ($ExpectedStatus -join ',') "$($response.StatusCode)" $statusOk $response.Raw

    $after = Get-Bitacora -AdminHeaders $AdminHeaders
    $newEntries = @(Get-NewBitacoraEntries -Before $before -After $after -Actions $ExpectedNewActions)
    Add-CreatedBitacoraIds $newEntries

    $actionsText = if ($newEntries.Count -eq 0) { 'sin eventos nuevos' } else { ($newEntries.accion -join ',') }
    Add-Result "$Name - bitacora" "$ExpectedNewCount evento(s)" "$($newEntries.Count) evento(s): $actionsText" ($newEntries.Count -eq $ExpectedNewCount)

    return [pscustomobject]@{
        Response   = $response
        NewEntries = $newEntries
    }
}

function Remove-TestBitacoraEntries {
    if ($SkipCleanup -or $createdBitacoraIds.Count -eq 0) {
        return
    }

    $ids = @($createdBitacoraIds | Sort-Object -Unique)
    $idsCsv = $ids -join ','
    Write-Step "Limpiando bitacora de prueba: $idsCsv"

    $cleanupSqlPath = Join-Path (Get-Location) '.purchase-tests-cleanup.sql'
    $sql = "DELETE FROM bitacora WHERE id IN ($idsCsv) AND accion IN ('usuario.compra','usuario.compra_invalida');"
    Set-Content -Path $cleanupSqlPath -Value $sql -Encoding ASCII

    try {
        $mysqlCommand = "mysql -h192.168.56.12 -uLeoySeth -p'Khazix77bd@' mercadolibrenode < /vagrant/.purchase-tests-cleanup.sql"
        & vagrant @('ssh', 'backendnode', '-c', $mysqlCommand) | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudieron limpiar los registros de bitacora: $idsCsv"
        }
    }
    finally {
        if (Test-Path $cleanupSqlPath) {
            Remove-Item -LiteralPath $cleanupSqlPath -Force
        }
    }
}

try {
    Write-Step 'Autenticando administrador y usuario'
    $adminLogin = Invoke-ApiRequest -Method POST -Path '/api/auth' -Body @{
        email    = $AdminEmail
        password = $AdminPassword
    }
    Add-Result 'POST /api/auth admin' '200 con jwt' "$($adminLogin.StatusCode)" ($adminLogin.StatusCode -eq 200 -and $adminLogin.Json.jwt)

    $userLogin = Invoke-ApiRequest -Method POST -Path '/api/auth' -Body @{
        email    = $UserEmail
        password = $UserPassword
    }
    Add-Result 'POST /api/auth usuario' '200 con jwt' "$($userLogin.StatusCode)" ($userLogin.StatusCode -eq 200 -and $userLogin.Json.jwt)

    $adminHeaders = AuthHeader $adminLogin.Json.jwt
    $userHeaders = AuthHeader $userLogin.Json.jwt

    Write-Step 'Seleccionando producto existente para compras validas'
    $productsResponse = Invoke-ApiRequest -Method GET -Path '/api/productos' -Headers $userHeaders
    Add-Result 'GET /api/productos usuario' '200 con productos' "$($productsResponse.StatusCode)" ($productsResponse.StatusCode -eq 200 -and @($productsResponse.Json).Count -gt 0) $productsResponse.Raw

    $product = @($productsResponse.Json | Where-Object { $_.productoId -and [decimal]$_.precio -gt 0 } | Select-Object -First 1)
    if (-not $product) {
        throw 'No hay productos con precio mayor a cero para probar compras.'
    }

    $productId = [int]$product.productoId
    $price = [decimal]$product.precio
    Write-Step "Producto usado: id=$productId precio=$price"

    Write-Step 'Compra valida con rol Usuario'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra valida usuario' `
        -Headers $userHeaders `
        -Body (New-CompraBody -ProductoId $productId -Precio $price) `
        -ExpectedStatus @(204) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra') `
        -ExpectedNewCount 1 | Out-Null

    Write-Step 'Compra invalida: carrito vacio'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra invalida carrito vacio' `
        -Headers $userHeaders `
        -Body @{ articulos = @(); totalCompra = 0 } `
        -ExpectedStatus @(400) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra_invalida') `
        -ExpectedNewCount 1 | Out-Null

    Write-Step 'Compra invalida: producto inexistente'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra invalida producto inexistente' `
        -Headers $userHeaders `
        -Body @{ articulos = @(@{ productoId = 999999999; cantidad = 1; subtotal = 1 }); totalCompra = 1 } `
        -ExpectedStatus @(404) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra_invalida') `
        -ExpectedNewCount 1 | Out-Null

    Write-Step 'Compra invalida: subtotal alterado'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra invalida subtotal alterado' `
        -Headers $userHeaders `
        -Body (New-CompraBody -ProductoId $productId -Precio $price -SubtotalOverride ([math]::Round($price + 1, 2))) `
        -ExpectedStatus @(400) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra_invalida') `
        -ExpectedNewCount 1 | Out-Null

    Write-Step 'Compra invalida: total alterado'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra invalida total alterado' `
        -Headers $userHeaders `
        -Body (New-CompraBody -ProductoId $productId -Precio $price -TotalOverride ([math]::Round($price + 1, 2))) `
        -ExpectedStatus @(400) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra_invalida') `
        -ExpectedNewCount 1 | Out-Null

    Write-Step 'Compra con rol Administrador debe ser rechazada y no debe registrar compra'
    Invoke-PurchaseCase `
        -Name 'POST /api/bitacora/compra con rol admin' `
        -Headers $adminHeaders `
        -Body (New-CompraBody -ProductoId $productId -Precio $price) `
        -ExpectedStatus @(401) `
        -AdminHeaders $adminHeaders `
        -ExpectedNewActions @('usuario.compra', 'usuario.compra_invalida') `
        -ExpectedNewCount 0 | Out-Null

    Write-Host ''
    $results | Format-Table -AutoSize
    Write-Host ''
    Write-Step 'Suite de compras finalizada correctamente.'
}
finally {
    try {
        Remove-TestBitacoraEntries
    }
    finally {
        if (Test-Path $tempDir) {
            Remove-Item -LiteralPath $tempDir -Recurse -Force
        }
    }
}
