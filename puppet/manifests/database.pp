$backend_host = '192.168.56.10'
$database_host = '192.168.56.12'
$app_env = '/vagrant/backendnode/.env'

package { 'mysql-server':
  ensure => installed,
}

package { 'ufw':
  ensure => installed,
}

service { 'mysql':
  ensure  => running,
  enable  => true,
  require => Package['mysql-server'],
}

exec { 'configure_mysql_bind_address':
  command => "/usr/bin/bash -lc \"sed -i 's/^bind-address.*/bind-address = ${database_host}/' /etc/mysql/mysql.conf.d/mysqld.cnf && systemctl restart mysql\"",
  unless  => "/usr/bin/grep -q '^bind-address = ${database_host}' /etc/mysql/mysql.conf.d/mysqld.cnf",
  path    => ['/usr/bin', '/bin'],
  require => Service['mysql'],
}

file { '/usr/local/bin/configure_proyecto_seguridad_database.sh':
  ensure  => file,
  mode    => '0755',
  content => join([
    '#!/usr/bin/env bash',
    'set -euo pipefail',
    '',
    'env_file="/vagrant/backendnode/.env"',
    'backend_host="192.168.56.10"',
    '',
    'read_env() {',
    '  local key="$1"',
    '  grep -m1 "^${key}=" "$env_file" | cut -d= -f2- | tr -d "\r"',
    '}',
    '',
    'sql_escape() {',
    "  printf \"%s\" \"\$1\" | sed \"s/'/''/g\"",
    '}',
    '',
    'db_name="$(read_env DB_DATABASE)"',
    'db_user="$(read_env DB_USER)"',
    'db_password="$(read_env DB_PASSWORD)"',
    'db_password_sql="$(sql_escape "$db_password")"',
    '',
    'mysql <<SQL',
    "CREATE DATABASE IF NOT EXISTS \$db_name CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;",
    "CREATE USER IF NOT EXISTS '\$db_user'@'\$backend_host' IDENTIFIED BY '\$db_password_sql';",
    "ALTER USER '\$db_user'@'\$backend_host' IDENTIFIED BY '\$db_password_sql';",
    "GRANT ALL PRIVILEGES ON \$db_name.* TO '\$db_user'@'\$backend_host';",
    'FLUSH PRIVILEGES;',
    'SQL',
    '',
  ], "\n"),
}

exec { 'configure_database':
  command => '/usr/local/bin/configure_proyecto_seguridad_database.sh',
  path    => ['/usr/bin', '/bin'],
  require => [Service['mysql'], Exec['configure_mysql_bind_address'], File['/usr/local/bin/configure_proyecto_seguridad_database.sh']],
}

file { '/usr/local/bin/configure_proyecto_seguridad_database_firewall.sh':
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
    'ufw allow from 192.168.56.10 to any port 3306 proto tcp',
    'ufw --force enable',
    'ufw reload',
  ], "\n"),
  require => Package['ufw'],
}

exec { 'configure_database_firewall':
  command => '/usr/local/bin/configure_proyecto_seguridad_database_firewall.sh',
  path    => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
  require => [Package['ufw'], File['/usr/local/bin/configure_proyecto_seguridad_database_firewall.sh'], Exec['configure_database']],
}
