Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-24.04"
  config.vm.synced_folder ".", "/vagrant", type: "virtualbox"

  config.vm.provision "shell", privileged: true, inline: <<-SHELL
    set -e
    apt-get update
    apt-get install -y puppet-agent
  SHELL

  config.vm.define "database" do |db|
    db.vm.hostname = "database"
    db.vm.network "private_network", ip: "192.168.56.12"

    db.vm.provider "virtualbox" do |vb|
      vb.name = "proyecto-seguridad-database"
      vb.memory = 1024
      vb.cpus = 1
    end

    db.vm.provision "puppet" do |puppet|
      puppet.binary_path = "/usr/bin"
      puppet.manifests_path = "puppet/manifests"
      puppet.manifest_file = "database.pp"
    end
  end

  config.vm.define "backendnode" do |node|
    node.vm.hostname = "backendnode"
    node.vm.network "private_network", ip: "192.168.56.10"
    node.vm.network "forwarded_port", guest: 443, host: 3443, host_ip: "127.0.0.1", auto_correct: true

    node.vm.provider "virtualbox" do |vb|
      vb.name = "proyecto-seguridad-backendnode"
      vb.memory = 2048
      vb.cpus = 1
    end

    node.vm.provision "puppet" do |puppet|
      puppet.binary_path = "/usr/bin"
      puppet.manifests_path = "puppet/manifests"
      puppet.manifest_file = "backendnode.pp"
    end
  end

  config.vm.define "frontendnet" do |dotnet|
    dotnet.vm.hostname = "frontendnet"
    dotnet.vm.network "private_network", ip: "192.168.56.11"
    dotnet.vm.network "forwarded_port", guest: 443, host: 8443, host_ip: "127.0.0.1", auto_correct: true

    dotnet.vm.provider "virtualbox" do |vb|
      vb.name = "proyecto-seguridad-frontendnet"
      vb.memory = 2048
      vb.cpus = 1
    end

    dotnet.vm.provision "puppet" do |puppet|
      puppet.binary_path = "/usr/bin"
      puppet.manifests_path = "puppet/manifests"
      puppet.manifest_file = "frontendnet.pp"
    end
  end
end
