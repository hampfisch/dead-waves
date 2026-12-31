"""Writes the text to paste under "User data" when creating the server: python3 tools/make_server_setup.py > build/server-setup.txt
On its first start a fresh Ubuntu server then installs the relay by itself and keeps it running and up to date."""
import os, re
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION = "4.7.2"
SUM = "9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65"
PORT = int(re.search(r"^port = (\d+)", open(f"{HERE}/data/online.cfg").read(), re.M)[1])
relay = open(f"{HERE}/relay/relay.gd").read(); project = open(f"{HERE}/relay/project.godot").read()
assert "END_OF_FILE" not in relay + project
print(f"""#!/bin/bash
# Dead Waves relay: runs once, by itself, when the server starts for the first time.
set -eux
export DEBIAN_FRONTEND=noninteractive
# a little room on disk for when memory is short
fallocate -l 1G /swap && chmod 600 /swap && mkswap /swap && swapon /swap && echo '/swap none swap sw 0 0' >> /etc/fstab
apt-get -o DPkg::Lock::Timeout=300 update
apt-get -o DPkg::Lock::Timeout=300 install -y unzip curl ufw unattended-upgrades libfontconfig1
useradd --system --home-dir /var/lib/relay --create-home --shell /usr/sbin/nologin relay
mkdir -p /opt/relay
cat > /opt/relay/project.godot <<'END_OF_FILE'
{project}END_OF_FILE
cat > /opt/relay/relay.gd <<'END_OF_FILE'
{relay}END_OF_FILE
cd /root
curl -fL --retry 5 -o godot.zip https://github.com/godotengine/godot/releases/download/{VERSION}-stable/Godot_v{VERSION}-stable_linux.x86_64.zip
echo "{SUM}  godot.zip" | sha512sum -c -
unzip -o godot.zip && install -m 755 Godot_v{VERSION}-stable_linux.x86_64 /opt/relay/godot && rm -f godot.zip Godot_v*
mkdir -p /opt/relay/.godot && chown relay /opt/relay/.godot
cat > /etc/systemd/system/relay.service <<'END_OF_FILE'
[Unit]
Description=Dead Waves relay
After=network-online.target
Wants=network-online.target
[Service]
User=relay
ExecStart=/opt/relay/godot --headless --path /opt/relay -s relay.gd -- port={PORT}
Restart=always
RestartSec=3
MemoryMax=350M
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/lib/relay /opt/relay/.godot
PrivateTmp=yes
PrivateDevices=yes
[Install]
WantedBy=multi-user.target
END_OF_FILE
# closed to everything but the game and its owner
# nobody can try passwords from outside; the owner still gets in through the Console button on the provider's website
echo 'PasswordAuthentication no' > /etc/ssh/sshd_config.d/00-relay.conf
systemctl reload ssh || systemctl reload sshd || true
ufw limit 22/tcp
ufw allow {PORT}/udp
ufw --force enable
systemctl daemon-reload
systemctl enable --now relay
echo RELAY READY""")
