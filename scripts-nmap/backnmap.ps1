Write-Host "=== Escaneo Nmap desde backendnode ===" -ForegroundColor Cyan

vagrant ssh backendnode -c "echo '--- IP de backendnode ---'; ip -4 addr show | grep 192.168.56; echo ''; echo '--- Escaneando database/backendnode/frontendnet ---'; nmap -sV -Pn --open 192.168.56.10 192.168.56.11 192.168.56.12"

