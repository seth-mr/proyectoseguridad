$app_dir = '/opt/backendnode'
$database_host = '192.168.56.12'
$server_name = 'backendnode.local'
$cert_dir = '/etc/ssl/proyecto-seguridad'

package { ['curl', 'ca-certificates', 'gnupg', 'rsync', 'build-essential', 'python3', 'make', 'g++', 'default-mysql-client', 'apache2', 'openssl', 'ufw']:
  ensure => installed,
}

exec { 'add_nodesource_node20_repo':
  command => '/usr/bin/curl -fsSL https://deb.nodesource.com/setup_20.x | /usr/bin/bash -',
  creates => '/etc/apt/sources.list.d/nodesource.list',
  path    => ['/usr/bin', '/bin'],
  require => Package['curl'],
}

package { 'nodejs':
  ensure  => installed,
  require => Exec['add_nodesource_node20_repo'],
}

exec { 'install_pm2':
  command => '/usr/bin/npm install -g pm2',
  unless  => '/usr/bin/test -x /usr/bin/pm2',
  path    => ['/usr/bin', '/bin'],
  require => Package['nodejs'],
}

file { $app_dir:
  ensure => directory,
  owner  => 'vagrant',
  group  => 'vagrant',
  mode   => '0755',
}

file { "${app_dir}/log":
  ensure  => directory,
  owner   => 'vagrant',
  group   => 'vagrant',
  mode    => '0755',
  require => File[$app_dir],
}

file { "${app_dir}/uploads":
  ensure  => directory,
  owner   => 'vagrant',
  group   => 'vagrant',
  mode    => '0755',
  require => File[$app_dir],
}

exec { 'sync_backendnode_source':
  command => "/usr/bin/rsync -a --delete --exclude '.git' --exclude 'node_modules' --exclude 'log' /vagrant/backendnode/ ${app_dir}/",
  path    => ['/usr/bin', '/bin'],
  require => [Package['rsync'], File[$app_dir]],
}

exec { 'set_backendnode_database_host':
  command => "/usr/bin/bash -lc \"sed -i 's/\\r$//' ${app_dir}/.env && sed -i 's/^DB_HOST=.*/DB_HOST=${database_host}/' ${app_dir}/.env && (grep -q '^SERVER_HOST=' ${app_dir}/.env && sed -i 's/^SERVER_HOST=.*/SERVER_HOST=127.0.0.1/' ${app_dir}/.env || echo 'SERVER_HOST=127.0.0.1' >> ${app_dir}/.env)\"",
  path    => ['/usr/bin', '/bin'],
  require => Exec['sync_backendnode_source'],
}

exec { 'wait_for_database':
  command => "/usr/bin/bash -lc 'env_file=${app_dir}/.env; read_env() { grep -m1 \"^\$1=\" \"\$env_file\" | cut -d= -f2- | tr -d \"\\r\"; }; db_host=\$(read_env DB_HOST); db_user=\$(read_env DB_USER); db_password=\$(read_env DB_PASSWORD); for i in {1..60}; do mysql -h\"\$db_host\" -u\"\$db_user\" -p\"\$db_password\" -e \"SELECT 1\" >/dev/null 2>&1 && exit 0; sleep 2; done; exit 1'",
  path    => ['/usr/bin', '/bin'],
  require => [Package['default-mysql-client'], Exec['set_backendnode_database_host']],
  timeout => 130,
}

exec { 'install_backendnode_dependencies':
  command     => '/usr/bin/npm ci',
  cwd         => $app_dir,
  user        => 'vagrant',
  environment => ['HOME=/home/vagrant'],
  path        => ['/usr/bin', '/bin'],
  timeout     => 900,
  require     => [Package['nodejs'], Exec['set_backendnode_database_host']],
  subscribe   => Exec['sync_backendnode_source'],
  refreshonly => false,
}

exec { 'run_backendnode_migrations':
  command     => '/usr/bin/npm run migrate',
  cwd         => $app_dir,
  user        => 'vagrant',
  environment => ['HOME=/home/vagrant'],
  path        => ['/usr/bin', '/bin'],
  timeout     => 300,
  require     => [Exec['install_backendnode_dependencies'], Exec['wait_for_database']],
}

service { 'backendnode':
  ensure => stopped,
  enable => false,
}

file { '/etc/systemd/system/backendnode.service':
  ensure => absent,
  notify => Exec['reload_systemd_after_backendnode_service_removal'],
}

exec { 'reload_systemd_after_backendnode_service_removal':
  command     => '/usr/bin/systemctl daemon-reload',
  refreshonly => true,
}

file { "${app_dir}/ecosystem.config.js":
  ensure  => file,
  owner   => 'vagrant',
  group   => 'vagrant',
  mode    => '0644',
  content => "module.exports = {\n  apps: [\n    {\n      name: 'backendnode',\n      cwd: '${app_dir}',\n      script: 'npm',\n      args: 'start',\n      interpreter: 'none',\n      env: {\n        HOME: '/home/vagrant'\n      }\n    }\n  ]\n};\n",
  require => Exec['run_backendnode_migrations'],
}

exec { 'configure_backendnode_pm2':
  command     => "/usr/bin/bash -lc 'cd ${app_dir} && if /usr/bin/pm2 describe backendnode >/dev/null 2>&1; then /usr/bin/pm2 restart ecosystem.config.js --only backendnode --update-env; else /usr/bin/pm2 start ecosystem.config.js --only backendnode --update-env; fi && /usr/bin/pm2 save'",
  cwd         => $app_dir,
  user        => 'vagrant',
  environment => ['HOME=/home/vagrant', 'PM2_HOME=/home/vagrant/.pm2'],
  path        => ['/usr/bin', '/bin'],
  require     => [Exec['install_pm2'], Exec['run_backendnode_migrations'], File["${app_dir}/ecosystem.config.js"], Exec['reload_systemd_after_backendnode_service_removal']],
  subscribe   => [Exec['sync_backendnode_source'], Exec['set_backendnode_database_host'], File["${app_dir}/ecosystem.config.js"]],
  refreshonly => false,
}

file { '/etc/systemd/system/pm2-vagrant.service':
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "[Unit]\nDescription=PM2 process manager for vagrant\nDocumentation=https://pm2.keymetrics.io/\nAfter=network.target\n\n[Service]\nType=simple\nUser=vagrant\nEnvironment=PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin\nEnvironment=PM2_HOME=/home/vagrant/.pm2\nRestart=on-failure\nExecStart=/usr/lib/node_modules/pm2/bin/pm2 resurrect --no-daemon\nExecReload=/usr/lib/node_modules/pm2/bin/pm2 reload all\nExecStop=/usr/lib/node_modules/pm2/bin/pm2 kill\n\n[Install]\nWantedBy=multi-user.target\n",
  require => Exec['install_pm2'],
  notify  => Exec['reload_systemd_pm2_vagrant'],
}

exec { 'reload_systemd_pm2_vagrant':
  command     => '/usr/bin/systemctl daemon-reload',
  refreshonly => true,
}

exec { 'reset_failed_pm2_vagrant':
  command => '/usr/bin/systemctl reset-failed pm2-vagrant',
  onlyif  => '/usr/bin/systemctl --quiet is-failed pm2-vagrant',
  path    => ['/usr/bin', '/bin'],
}

service { 'pm2-vagrant':
  ensure    => running,
  enable    => true,
  require   => [File['/etc/systemd/system/pm2-vagrant.service'], Exec['configure_backendnode_pm2'], Exec['reload_systemd_pm2_vagrant'], Exec['reset_failed_pm2_vagrant']],
  subscribe => [Exec['configure_backendnode_pm2'], File['/etc/systemd/system/pm2-vagrant.service']],
}

file { $cert_dir:
  ensure => directory,
  owner  => 'root',
  group  => 'root',
  mode   => '0755',
}

file { "${cert_dir}/backendnode-openssl.cnf":
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "[req]\ndefault_bits = 2048\nprompt = no\ndefault_md = sha256\nx509_extensions = v3_req\ndistinguished_name = dn\n\n[dn]\nCN = ${server_name}\n\n[v3_req]\nsubjectAltName = @alt_names\n\n[alt_names]\nDNS.1 = ${server_name}\nDNS.2 = localhost\nIP.1 = 127.0.0.1\nIP.2 = 192.168.56.10\n",
  require => File[$cert_dir],
}

exec { 'generate_backendnode_self_signed_cert':
  command => "/usr/bin/openssl req -x509 -nodes -days 3650 -newkey rsa:2048 -keyout ${cert_dir}/backendnode.key -out ${cert_dir}/backendnode.crt -config ${cert_dir}/backendnode-openssl.cnf",
  creates => "${cert_dir}/backendnode.crt",
  path    => ['/usr/bin', '/bin'],
  require => [Package['openssl'], File["${cert_dir}/backendnode-openssl.cnf"]],
}

exec { 'enable_backendnode_apache_modules':
  command => '/usr/sbin/a2enmod ssl proxy proxy_http headers rewrite',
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

file { '/etc/apache2/sites-available/backendnode-ssl.conf':
  ensure  => file,
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  content => "<VirtualHost *:443>\n    ServerName ${server_name}\n\n    SSLEngine on\n    SSLCertificateFile ${cert_dir}/backendnode.crt\n    SSLCertificateKeyFile ${cert_dir}/backendnode.key\n\n    ProxyPreserveHost On\n    ProxyPass / http://127.0.0.1:3000/\n    ProxyPassReverse / http://127.0.0.1:3000/\n\n    RequestHeader set X-Forwarded-Proto \"https\"\n    RequestHeader set X-Real-IP %{REMOTE_ADDR}s\n    Header always set X-Content-Type-Options \"nosniff\"\n    Header always set X-Frame-Options \"DENY\"\n    Header always set Referrer-Policy \"strict-origin-when-cross-origin\"\n\n    ErrorLog /var/log/apache2/backendnode_ssl_error.log\n    CustomLog /var/log/apache2/backendnode_ssl_access.log combined\n</VirtualHost>\n",
  require => [Exec['generate_backendnode_self_signed_cert'], Exec['enable_backendnode_apache_modules']],
}

exec { 'enable_backendnode_ssl_site':
  command => '/usr/sbin/a2dissite 000-default >/dev/null 2>&1; /usr/sbin/a2ensite backendnode-ssl',
  unless  => '/usr/bin/test -e /etc/apache2/sites-enabled/backendnode-ssl.conf',
  path    => ['/usr/sbin', '/usr/bin', '/bin'],
  require => File['/etc/apache2/sites-available/backendnode-ssl.conf'],
  notify  => Service['apache2'],
}

service { 'apache2':
  ensure    => running,
  enable    => true,
  subscribe => [File['/etc/apache2/sites-available/backendnode-ssl.conf'], File['/etc/apache2/ports.conf']],
  require   => [Exec['enable_backendnode_ssl_site'], Service['pm2-vagrant']],
}

file { '/usr/local/bin/configure_proyecto_seguridad_backendnode_firewall.sh':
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

exec { 'configure_backendnode_firewall':
  command => '/usr/local/bin/configure_proyecto_seguridad_backendnode_firewall.sh',
  path    => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
  require => [Package['ufw'], File['/usr/local/bin/configure_proyecto_seguridad_backendnode_firewall.sh'], Service['apache2']],
}
