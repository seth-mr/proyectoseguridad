$ErrorActionPreference = "Stop"

# Ejecuta desde la carpeta donde está este script
Set-Location -Path $PSScriptRoot

$inputFile = "proyecto-final.adoc"
$outputFile = "proyecto-final.pdf"
$diagramDir = "diagramas-plantuml"

if (-not (Test-Path $inputFile)) {
    Write-Error "No se encontro el archivo de entrada: $inputFile"
    exit 1
}

if (-not (Test-Path $diagramDir)) {
    New-Item -ItemType Directory -Path $diagramDir | Out-Null
}

# Usa asciidoctor-pdf desde PATH si existe, o desde la ruta de Ruby instalada
$asciidoctorPdf = $null
$cmd = Get-Command asciidoctor-pdf -ErrorAction SilentlyContinue
if ($cmd) {
    $asciidoctorPdf = $cmd.Source
} elseif (Test-Path "C:\Ruby33-x64\bin\asciidoctor-pdf.bat") {
    $asciidoctorPdf = "C:\Ruby33-x64\bin\asciidoctor-pdf.bat"
} else {
    Write-Error "No se encontro asciidoctor-pdf. Instala la gema 'asciidoctor-pdf'."
    exit 1
}

# En Ruby, el adaptador PlantUML se carga como 'asciidoctor-diagram/plantuml'.
# Se fuerzan carpeta de salida y cache para centralizar los archivos de diagramas.
& $asciidoctorPdf -a "imagesoutdir=$diagramDir" -a "diagram-cachedir=$diagramDir/.cache" -r asciidoctor-diagram -r asciidoctor-diagram/plantuml $inputFile

if ($LASTEXITCODE -ne 0) {
    Write-Error "La compilacion fallo con codigo $LASTEXITCODE"
    exit $LASTEXITCODE
}

if (Test-Path $outputFile) {
    Write-Host "PDF generado correctamente: $outputFile"
    exit 0
}

Write-Error "La compilacion termino sin errores, pero no se encontro $outputFile"
exit 1
