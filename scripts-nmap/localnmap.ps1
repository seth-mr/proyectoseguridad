$nmap = "C:\Program Files (x86)\Nmap\nmap.exe"

Write-Host "=== ESCANEO NMAP DESDE WINDOWS / HOST ===" -ForegroundColor Cyan
Write-Host ""

Write-Host "=== BACKEND: backendnode | IP: 192.168.56.10 ===" -ForegroundColor Yellow
& $nmap -sV -Pn --open 192.168.56.10

Write-Host ""
Write-Host "=== FRONTEND: frontendnet | IP: 192.168.56.11 ===" -ForegroundColor Yellow
& $nmap -sV -Pn --open 192.168.56.11

Write-Host ""
Write-Host "=== BASE DE DATOS: database | IP: 192.168.56.12 ===" -ForegroundColor Yellow
& $nmap -sV -Pn --open 192.168.56.12

Write-Host ""
Write-Host "=== ESCANEO FINALIZADO ===" -ForegroundColor Green