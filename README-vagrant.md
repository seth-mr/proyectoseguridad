# Proyecto Seguridad

Entorno local con Vagrant, VirtualBox y Puppet. El proyecto queda separado en tres VMs:

- `database`: MySQL.
- `backendnode`: API Node.js con Apache HTTPS.
- `frontendnet`: frontend ASP.NET Core con Apache HTTPS.

La carpeta de trabajo sigue siendo `C:\Proyecto Seguridad`. Vagrant monta esa carpeta como `/vagrant` dentro de las VMs y Puppet copia lo necesario a `/opt`.

## URLs principales

Desde Windows:

| Servicio | URL |
| --- | --- |
| Frontend | `https://localhost:8443` |
| Backend | `https://localhost:3443` |
| Swagger | `https://localhost:3443/swagger` |

Los certificados son autofirmados. En navegador local es normal aceptar la advertencia.

## VMs

| VM | IP | Servicio |
| --- | --- | --- |
| `database` | `192.168.56.12` | MySQL |
| `backendnode` | `192.168.56.10` | Node.js + Apache |
| `frontendnet` | `192.168.56.11` | ASP.NET Core + Apache |

Puertos publicados en Windows:

| VM | Guest | Host | Uso |
| --- | --- | --- | --- |
| `backendnode` | `443` | `3443` | API/Swagger |
| `frontendnet` | `443` | `8443` | Frontend |
| `database` | `22` | `2222` | SSH |
| `backendnode` | `22` | `2200` | SSH |
| `frontendnet` | `22` | `2201` | SSH |

MySQL no publica `3306` hacia Windows. Para entrar desde Windows se usa tunel por `backendnode`.

## Arranque

Desde PowerShell:

```powershell
cd "C:\Proyecto Seguridad"
vagrant up
```

Arrancar solo una VM:

```powershell
vagrant up database
vagrant up backendnode
vagrant up frontendnet
```

Ver estado:

```powershell
vagrant status
```

Entrar por SSH:

```powershell
vagrant ssh database
vagrant ssh backendnode
vagrant ssh frontendnet
```

Reaplicar Puppet:

```powershell
vagrant provision database
vagrant provision backendnode
vagrant provision frontendnet
```

Apagar o borrar:

```powershell
vagrant halt
vagrant destroy
```

## Flujo de red

Frontend:

```text
Windows -> localhost:8443 -> frontendnet:443 -> Apache -> 127.0.0.1:8080
```

Backend:

```text
Windows -> localhost:3443 -> backendnode:443 -> Apache -> 127.0.0.1:3000
```

API usada por el frontend:

```text
frontendnet -> https://192.168.56.10 -> backendnode
```

Imagenes y llamadas `/api` vistas desde el navegador:

```text
https://localhost:8443/api/... -> frontendnet Apache -> backendnode
```

Base de datos:

```text
backendnode -> 192.168.56.12:3306
```

## Que hace Puppet

### `database`

- Instala `mysql-server`.
- Configura MySQL para escuchar en `192.168.56.12`.
- Crea la base `mercadolibrenode`.
- Crea el usuario de app tomando datos de `backendnode/.env`.
- Permite MySQL solo desde `backendnode`.

### `backendnode`

- Instala Node.js 20 y cliente MySQL.
- Copia `backendnode` a `/opt/backendnode`.
- Cambia `DB_HOST` a `192.168.56.12`.
- Ejecuta `npm ci` y migraciones.
- Levanta la app con PM2.
- Deja Apache como proxy HTTPS hacia Node en `127.0.0.1:3000`.

Los uploads quedan en:

```text
/opt/backendnode/uploads
```

### `frontendnet`

- Instala el SDK de .NET.
- Copia `frontendnet` a `/opt/frontendnet`.
- Publica la app en `/opt/frontendnet/publish`.
- Levanta el servicio `frontendnet` con `systemd`.
- Deja Apache como proxy HTTPS hacia ASP.NET Core en `127.0.0.1:8080`.
- Usa `URLWebAPI=https://192.168.56.10` para llamadas internas al backend.
- Expone `/api/` por el mismo origen del frontend para que las imagenes carguen en el navegador.

## Desarrollo

Edita en Windows y reprovisiona la VM que corresponda.

Backend:

```powershell
vagrant provision backendnode
```

Frontend:

```powershell
vagrant provision frontendnet
```

Base de datos:

```powershell
vagrant provision database
```

Puppet sincroniza desde `/vagrant` hacia `/opt`. Esto evita usar dependencias compiladas en Windows dentro de Linux.

## MySQL

Entrar desde la VM `database`:

```powershell
vagrant ssh database
```

```bash
sudo mysql mercadolibrenode
```

Entrar desde Windows con tunel:

```powershell
vagrant ssh backendnode -- -N -L 13306:192.168.56.12:3306
```

En otra ventana:

```powershell
mysql -h 127.0.0.1 -P 13306 -u LeoySeth -p mercadolibrenode
```

Password:

```text
Khazix77bd@
```

## Usuarios de prueba

Administrador:

```text
cuentadesoportea@gmail.com
Administrador1234@
```

Usuario:

```text
cuentadesoportec@gmail.com
Usuario1234@
```

## Imagenes de productos

El frontend valida JPG de hasta `100 KB`.

El backend usa Multer y acepta JPG hasta `2 MB`. Si se sube por la pagina, aplica el limite del frontend; si se sube directo por API, aplica el limite del backend.

Los archivos se guardan fuera de la base cuando `FILES_IN_BD=false`:

```text
/opt/backendnode/uploads
```

El registro queda en la tabla `archivo`, y el producto apunta a la imagen con `producto.archivoid`.

## Logs

Backend:

```bash
pm2 logs backendnode
sudo systemctl status pm2-vagrant
sudo tail -f /var/log/apache2/backendnode_ssl_error.log
```

Frontend:

```bash
sudo journalctl -u frontendnet -f
sudo systemctl status frontendnet
sudo tail -f /var/log/apache2/frontendnet_ssl_error.log
```

MySQL:

```bash
sudo journalctl -u mysql -f
```

## Comprobaciones rapidas

Desde Windows:

```powershell
curl.exe -k https://localhost:8443/
curl.exe -k https://localhost:8443/api/archivos/1
curl.exe -k https://localhost:3443/swagger
```

Dentro de una VM:

```bash
sudo ufw status numbered
sudo ss -ltnp
```

PM2:

```bash
pm2 ls
pm2 restart backendnode
```

## Seguridad del entorno

Reglas principales:

- `database` permite `3306` solo desde `192.168.56.10`.
- `backendnode` publica HTTPS por Apache; Node escucha solo en `127.0.0.1:3000`.
- `frontendnet` publica HTTPS por Apache; ASP.NET Core escucha solo en `127.0.0.1:8080`.
- Windows entra a la app por `8443` y al backend por `3443`.

No deberia haber acceso directo desde Windows a:

- `backendnode:3000`
- `frontendnet:8080`
- `database:3306`

## Archivos importantes

- [Vagrantfile](</C:/Proyecto Seguridad/Vagrantfile>)
- [database.pp](</C:/Proyecto Seguridad/puppet/manifests/database.pp>)
- [backendnode.pp](</C:/Proyecto Seguridad/puppet/manifests/backendnode.pp>)
- [frontendnet.pp](</C:/Proyecto Seguridad/puppet/manifests/frontendnet.pp>)
