#!/usr/bin/env bash

set -euo pipefail

read -r -p "Enter username: " USERNAME

echo "=== UPDATE SYSTEM ==="
apt update -y
apt upgrade -y

echo "=== INSTALL BASIC TOOLS ==="
apt install -y sudo curl ca-certificates gnupg

echo "=== VALIDATE USER ==="
if ! id "$USERNAME" >/dev/null 2>&1; then
  echo "User $USERNAME does not exist"
  exit 1
fi

echo "=== CONFIGURE SUDO ==="
usermod -aG sudo "$USERNAME"

echo "=== INSTALL OPENSSH ==="
apt install -y openssh-server
systemctl enable ssh
systemctl restart ssh

echo "=== SECURE SSH CONFIG ==="

SSHD_CONFIG="/etc/ssh/sshd_config"

grep -q "^PermitRootLogin" "$SSHD_CONFIG" && \
sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' "$SSHD_CONFIG" || \
echo "PermitRootLogin no" >> "$SSHD_CONFIG"

grep -q "^PasswordAuthentication" "$SSHD_CONFIG" && \
sed -i 's/^PasswordAuthentication.*/PasswordAuthentication no/' "$SSHD_CONFIG" || \
echo "PasswordAuthentication no" >> "$SSHD_CONFIG"

systemctl restart ssh

echo "=== INSTALL FAIL2BAN ==="
apt install -y fail2ban

cp /etc/fail2ban/jail.conf /etc/fail2ban/jail.local

cat > /etc/fail2ban/jail.local <<'EOF'
[sshd]
enabled = true
port = ssh
maxretry = 5
findtime = 10m
bantime = 1h
EOF

systemctl enable fail2ban
systemctl restart fail2ban

echo "=== INSTALL NGINX ==="
apt install -y nginx
systemctl enable nginx
systemctl start nginx

echo "=== INSTALL NODE.JS (NVM) ==="

sudo -u "$USERNAME" bash <<'EOF'
set -euo pipefail

export NVM_DIR="$HOME/.nvm"

curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | bash

# shellcheck disable=SC1090
. "$NVM_DIR/nvm.sh"

nvm install --lts
nvm alias default lts/*
EOF

echo "=== INSTALL DOCKER ==="

install -m 0755 -d /etc/apt/keyrings

curl -fsSL https://download.docker.com/linux/debian/gpg | \
gpg --dearmor -o /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian \
$(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
tee /etc/apt/sources.list.d/docker.list > /dev/null

apt update -y

apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

systemctl enable docker
systemctl start docker

usermod -aG docker "$USERNAME"

echo "=== DONE ==="
echo "REBOOT REQUIRED"
