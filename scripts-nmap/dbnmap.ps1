Write-Host "=== Escaneo Nmap desde database ===" -ForegroundColor Cyan

vagrant ssh database -c "echo '--- IP de database ---'; ip -4 addr show | grep 192.168.56; echo ''; echo '--- Escaneando database/backendnode/frontendnet ---'; nmap -sV -Pn --open 192.168.56.10 192.168.56.11 192.168.56.12"