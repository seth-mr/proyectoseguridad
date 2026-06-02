$app_dir = '/opt/frontendnet'
$publish_dir = '/opt/frontendnet/publish'
$server_name = 'frontendnet.local'
$cert_dir = '/etc/ssl/proyecto-seguridad'

package { ['ca-certificates', 'rsync', 'apache2', 'openssl', 'ufw']:
  ensure => installed,
}

package { 'dotnet-sdk-10.0':
  ensure => installed,
}

file { $app_dir:
  ensure => directory,
  owner  => 'vagrant',
  group  => 'vagrant',
  mode   => '0755',
}

file { $publish_dir:
  ensure  => directory,
  owner   => 'vagrant',
  group   => 'vagrant',
  mode    => '0755',
  require => File[$app_dir],
}

exec { 'sync_frontendnet_source':
  command => "/usr/bin/rsync -a --delete --exclude '.git' --exclude 'bin' --exclude 'obj' /vagrant/frontendnet/ ${app_dir}/",
  path    => ['/usr/bin', '/bin'],
  require => [Package['rsync'], File[$app_dir]],
}

exec { 'restore_frontendnet_dependencies':
  command     => '/usr/bin/dotnet restore',
  cwd         => $app_dir,
  user        => 'vagrant',
  environment => ['HOME=/home/vagrant'],
  path        => ['/usr/bin', '/bin'],
  timeout     => 900,
  require     => [Package['dotnet-sdk-10.0'], Exec['sync_frontendnet_source']],
}

exec { 'publish_frontendnet':
  command     => "/usr/bin/dotnet publish -c Release -o ${publish_dir} --no-restore",
  cwd         => $app_dir,
  user        => 'vagrant',
  environment => ['HOME=/home/vagrant'],
  path        => ['/usr/bin', '/bin'],
  timeout     => 900,
  require     => [Exec['restore_frontendnet_dependencies'], File[$publish_dir]],
}

exec { 'trust_backendnode_self_signed_cert':
  command => "/usr/bin/bash -lc 'set -e; tmp=\$(mktemp); trap \"rm -f \"\"\$tmp\"\"\" EXIT; echo QUIT | openssl s_client -connect 192.168.56.10:443 -servername backendnode.local -showcerts 2>/dev/null | sed -n \"/BEGIN CERTIFICATE/,/END CERTIFICATE/p\" > \"\$tmp\"; test -s \"\$tmp\"; install -m 0644 \"\$tmp\" /usr/local/share/ca-certificates/backendnode.crt; update-ca-certificates'",
  unless  => "/usr/bin/bash -lc 'set -e; test -f /usr/local/share/ca-certificates/backendnode.crt; tmp=\$(mktemp); trap \"rm -f \"\"\$tmp\"\"\" EXIT; echo QUIT | openssl s_client -connect 192.168.56.10:443 -servername backendnode.local -showcerts 2>/dev/null | sed -n \"/BEGIN CERTIFICATE/,/END CERTIFICATE/p\" > \"\$tmp\"; test -s \"\$tmp\"; cmp -s \"\$tmp\" /usr/local/share/ca-certificates/backendnode.crt'",
  path    => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
  require => [Package['openssl'], Package['ca-certificates']],
  notify  => Service['frontendnet'],
}

file { '/etc/systemd/system/frontendnet.service':
  ensure  => file,
  mode    => '0644',
  content => "[Unit]\nDescription=Proyecto Seguridad Frontend .NET\nAfter=network.target\n\n[Service]\nType=simple\nWorkingDirectory=${publish_dir}\nExecStart=/usr/bin/dotnet ${publish_dir}/frontendnet.dll --urls http://127.0.0.1:8080\nRestart=always\nRestartSec=5\nUser=vagrant\nGroup=vagrant\nEnvironment=HOME=/home/vagrant\nEnvironment=ASPNETCORE_ENVIRONMENT=Development\nEnvironment=URLWebAPI=https://192.168.56.10\nEnvironment=PUBLIC_URL_WEB_API=\n\n[Install]\nWantedBy=multi-user.target\n",
  require => [Exec['publish_frontendnet'], Exec['trust_backendnode_self_signed_cert']],
}

file { '/etc/systemd/system/apache2.service.d':
  ensure => directory,
  owner  => 'root',
  group  => 'root',
  mode   => '0755',
}

file { '/etc/systemd/system/apache2.service.d/restart.conf':
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "[Service]\nRestart=on-failure\nRestartSec=5\n",
  require => File['/etc/systemd/system/apache2.service.d'],
}

exec { 'reload_systemd_frontend_services':
  command     => '/usr/bin/systemctl daemon-reload',
  refreshonly => true,
  subscribe   => [File['/etc/systemd/system/frontendnet.service'], File['/etc/systemd/system/apache2.service.d/restart.conf']],
  before      => [Service['frontendnet'], Service['apache2']],
}

service { 'frontendnet':
  ensure    => running,
  enable    => true,
  subscribe => [File['/etc/systemd/system/frontendnet.service'], Exec['sync_frontendnet_source'], Exec['publish_frontendnet']],
  require   => [File['/etc/systemd/system/frontendnet.service'], Exec['publish_frontendnet']],
}

file { $cert_dir:
  ensure => directory,
  owner  => 'root',
  group  => 'root',
  mode   => '0755',
}

file { "${cert_dir}/frontendnet-openssl.cnf":
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "[req]\ndefault_bits = 2048\nprompt = no\ndefault_md = sha256\nx509_extensions = v3_req\ndistinguished_name = dn\n\n[dn]\nCN = ${server_name}\n\n[v3_req]\nsubjectAltName = @alt_names\n\n[alt_names]\nDNS.1 = ${server_name}\nDNS.2 = localhost\nIP.1 = 127.0.0.1\nIP.2 = 192.168.56.11\n",
  require => File[$cert_dir],
}

exec { 'generate_frontendnet_self_signed_cert':
  command => "/usr/bin/openssl req -x509 -nodes -days 3650 -newkey rsa:2048 -keyout ${cert_dir}/frontendnet.key -out ${cert_dir}/frontendnet.crt -config ${cert_dir}/frontendnet-openssl.cnf",
  creates => "${cert_dir}/frontendnet.crt",
  path    => ['/usr/bin', '/bin'],
  require => [Package['openssl'], File["${cert_dir}/frontendnet-openssl.cnf"]],
}

exec { 'enable_frontendnet_apache_modules':
  command => '/usr/sbin/a2enmod ssl proxy proxy_http headers rewrite ssl',
  unless  => '/usr/bin/test -e /etc/apache2/mods-enabled/ssl.load -a -e /etc/apache2/mods-enabled/proxy.load -a -e /etc/apache2/mods-enabled/proxy_http.load -a -e /etc/apache2/mods-enabled/headers.load -a -e /etc/apache2/mods-enabled/rewrite.load',
  path    => ['/usr/sbin', '/usr/bin', '/bin'],
  require => Package['apache2'],
}

file { '/etc/apache2/ports.conf':
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "Listen 443\n",
  require => Package['apache2'],
  notify  => Service['apache2'],
}

file { '/etc/apache2/sites-available/frontendnet-ssl.conf':
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "<VirtualHost *:443>\n    ServerName ${server_name}\n\n    SSLEngine on\n    SSLCertificateFile ${cert_dir}/frontendnet.crt\n    SSLCertificateKeyFile ${cert_dir}/frontendnet.key\n\n    SSLProxyEngine On\n    ProxyPreserveHost On\n    ProxyPass /api/ https://192.168.56.10/api/\n    ProxyPassReverse /api/ https://192.168.56.10/api/\n    ProxyPass / http://127.0.0.1:8080/\n    ProxyPassReverse / http://127.0.0.1:8080/\n\n    RequestHeader set X-Forwarded-Proto \"https\"\n    RequestHeader set X-Real-IP %{REMOTE_ADDR}s\n    Header always set X-Content-Type-Options \"nosniff\"\n    Header always set X-Frame-Options \"DENY\"\n    Header always set Referrer-Policy \"strict-origin-when-cross-origin\"\n\n    ErrorLog /var/log/apache2/frontendnet_ssl_error.log\n    CustomLog /var/log/apache2/frontendnet_ssl_access.log combined\n</VirtualHost>\n",
  require => [Exec['generate_frontendnet_self_signed_cert'], Exec['enable_frontendnet_apache_modules']],
}

exec { 'enable_frontendnet_ssl_site':
  command => '/usr/sbin/a2dissite 000-default >/dev/null 2>&1; /usr/sbin/a2ensite frontendnet-ssl',
  unless  => '/usr/bin/test -e /etc/apache2/sites-enabled/frontendnet-ssl.conf',
  path    => ['/usr/sbin', '/usr/bin', '/bin'],
  require => File['/etc/apache2/sites-available/frontendnet-ssl.conf'],
  notify  => Service['apache2'],
}

service { 'apache2':
  ensure    => running,
  enable    => true,
  subscribe => [File['/etc/apache2/sites-available/frontendnet-ssl.conf'], File['/etc/apache2/ports.conf'], File['/etc/systemd/system/apache2.service.d/restart.conf']],
  require   => [Exec['enable_frontendnet_ssl_site'], Service['frontendnet']],
}

file { '/usr/local/bin/configure_proyecto_seguridad_frontendnet_firewall.sh':
  ensure  => file,
  mode    => '0755',
  content => join([
    '#!/usr/bin/env bash',
    'set -euo pipefail',
    '',
    'ufw --force reset',
    'ufw default deny incoming',
    'ufw default allow outgoing',
    'ufw allow 22/tcp',
    'ufw allow 443/tcp',
    'ufw --force enable',
    'ufw reload',
  ], "\n"),
  require => Package['ufw'],
}

exec { 'configure_frontendnet_firewall':
  command => '/usr/local/bin/configure_proyecto_seguridad_frontendnet_firewall.sh',
  path    => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
  require => [Package['ufw'], File['/usr/local/bin/configure_proyecto_seguridad_frontendnet_firewall.sh'], Service['apache2']],
}
