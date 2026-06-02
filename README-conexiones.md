# Conexiones del entorno

Notas rapidas para entrar a las VMs y a los servicios del proyecto desde Windows.

## URLs

| Servicio | URL |
| --- | --- |
| Frontend | `https://localhost:8443` |
| Backend | `https://localhost:3443` |
| Swagger | `https://localhost:3443/swagger` |

Los certificados son locales/autofirmados. Si el navegador avisa que no confia en el sitio, se puede continuar en este entorno.

## SSH

Desde PowerShell, primero entra a la carpeta del proyecto:

```powershell
cd "C:\Proyecto Seguridad"
```

Luego usa:

```powershell
vagrant ssh database
vagrant ssh backendnode
vagrant ssh frontendnet
```

Puertos SSH que normalmente quedan publicados:

| VM | Host | Puerto |
| --- | --- | --- |
| `database` | `127.0.0.1` | `2222` |
| `backendnode` | `127.0.0.1` | `2200` |
| `frontendnet` | `127.0.0.1` | `2201` |

Si Vagrant cambia alguno por choque de puertos, revisalo con:

```powershell
vagrant ssh-config database
vagrant ssh-config backendnode
vagrant ssh-config frontendnet
```

## MySQL

La base esta en la VM `database`, pero no se publica directo hacia Windows. El backend es el que tiene permiso para conectarse.

Para administrarla desde la VM:

```powershell
vagrant ssh database
```

Dentro de la VM:

```bash
sudo mysql mercadolibrenode
```

Comandos basicos:

```sql
SHOW TABLES;
exit;
```

## MySQL desde Windows

Abre un tunel pasando por `backendnode`:

```powershell
vagrant ssh backendnode -- -N -L 13306:192.168.56.12:3306
```

Deja esa ventana abierta. En otra ventana puedes entrar con:

```powershell
mysql -h 127.0.0.1 -P 13306 -u LeoySeth -p mercadolibrenode
```

Credenciales de la base:

| Campo | Valor |
| --- | --- |
| Host | `127.0.0.1` |
| Port | `13306` |
| User | `LeoySeth` |
| Password | `Khazix77bd@` |
| Database | `mercadolibrenode` |

El puerto `13306` solo existe mientras el tunel este corriendo.

## Como viaja el trafico

Frontend:

```text
Windows :8443 -> frontendnet:443 -> Apache -> ASP.NET Core :8080
```

Backend:

```text
Windows :3443 -> backendnode:443 -> Apache -> Node.js :3000
```

Imagenes/API vistas desde el frontend:

```text
Windows :8443/api -> frontendnet Apache -> backendnode HTTPS -> Node.js
```

MySQL:

```text
backendnode -> database:3306
```

La VM `database` acepta MySQL desde `192.168.56.10`, que es `backendnode`.

## Comprobaciones utiles

Ver puertos publicados:

```powershell
vagrant port database
vagrant port backendnode
vagrant port frontendnet
```

Probar frontend y backend:

```powershell
curl.exe -k https://localhost:8443/
curl.exe -k https://localhost:3443/swagger/
```

Dentro de una VM:

```bash
sudo ufw status numbered
sudo ss -ltnp
```
