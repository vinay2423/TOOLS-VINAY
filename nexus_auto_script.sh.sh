#!/bin/bash
# Nexus 3.70.4-02-java11 installation/removal script
# Download URL: https://download.sonatype.com/nexus/3/nexus-3.70.4-02-java11-unix.tar.gz

# Nexus variables
NEXUS_VERSION="3.70.4-02-java11"
NEXUS_ARCHIVE="nexus-${NEXUS_VERSION}-unix.tar.gz"
NEXUS_URL="https://download.sonatype.com/nexus/3/${NEXUS_ARCHIVE}"
INSTALL_DIR="/opt"
NEXUS_INSTALL_PATH="${INSTALL_DIR}/nexus"
NEXUS_DATA_DIR="${INSTALL_DIR}/sonatype-work"

ACTION=$1

install_nexus() {
  echo "🔧 Starting Nexus installation..."

  # Check for Java 11
  if ! java -version 2>&1 | grep '11' >/dev/null; then
    echo "❌ Java 11 is required. Please install OpenJDK 11 before continuing."
    exit 1
  fi

  echo "✅ Java 11 detected: $(java -version 2>&1 | head -n1)"

  # Create nexus user if not exists
  if ! id "nexus" &>/dev/null; then
    echo "👤 Creating 'nexus' user..."
    sudo useradd -r -m -d "$NEXUS_INSTALL_PATH" -s /bin/bash nexus
  fi

  cd "$INSTALL_DIR" || exit 1

  # Download Nexus
  if [[ ! -f "$NEXUS_ARCHIVE" ]]; then
    echo "⬇️  Downloading Nexus ${NEXUS_VERSION}..."
    sudo wget "$NEXUS_URL" || { echo "❌ Download failed."; exit 1; }
  else
    echo "📦 Nexus archive already downloaded."
  fi

  # Extract and move Nexus folder
  echo "📂 Extracting Nexus..."
  sudo tar -xzf "$NEXUS_ARCHIVE"
  EXTRACTED_DIR=$(tar -tzf "$NEXUS_ARCHIVE" | head -1 | cut -f1 -d"/")
  sudo mv "$EXTRACTED_DIR" "$NEXUS_INSTALL_PATH"

  # Create data directory
  sudo mkdir -p "$NEXUS_DATA_DIR"

  # Set permissions
  sudo chown -R nexus:nexus "$NEXUS_INSTALL_PATH" "$NEXUS_DATA_DIR"

  # Create nexus.rc
  echo 'run_as_user="nexus"' | sudo tee "$NEXUS_INSTALL_PATH/bin/nexus.rc" >/dev/null

  # Set Java path for Nexus
  JAVA_HOME_PATH=$(readlink -f $(which java) | sed 's:/bin/java::')
  echo "export INSTALL4J_JAVA_HOME=$JAVA_HOME_PATH" | sudo tee -a "$NEXUS_INSTALL_PATH/bin/nexus" >/dev/null

  # Create systemd service
  echo "🛠️  Creating systemd service..."
  sudo tee /etc/systemd/system/nexus.service >/dev/null <<EOF
[Unit]
Description=Nexus Repository Manager
After=network.target

[Service]
Type=forking
LimitNOFILE=65536
Environment=INSTALL4J_JAVA_HOME=$JAVA_HOME_PATH
ExecStart=${NEXUS_INSTALL_PATH}/bin/nexus start
ExecStop=${NEXUS_INSTALL_PATH}/bin/nexus stop
User=nexus
Restart=on-abort

[Install]
WantedBy=multi-user.target
EOF

  # Start Nexus
  echo "🚀 Starting Nexus service..."
  sudo systemctl daemon-reload
  sudo systemctl enable nexus
  sudo systemctl start nexus

  # Optional: Allow port 8081 in firewall
  sudo ufw allow 8081/tcp >/dev/null 2>&1 || true

  echo "✅ Nexus installed and running at: http://<your-server-ip>:8081"
  echo "🔐 Initial admin password:"
  sudo cat "$NEXUS_DATA_DIR/nexus3/admin.password" 2>/dev/null || echo "(Wait a few seconds for password file to generate)"
}

remove_nexus() {
  echo "❌ Removing Nexus and all related files..."

  sudo systemctl stop nexus 2>/dev/null
  sudo systemctl disable nexus 2>/dev/null
  sudo rm -f /etc/systemd/system/nexus.service
  sudo systemctl daemon-reload

  sudo pkill -u nexus 2>/dev/null
  sudo userdel -r nexus 2>/dev/null

  sudo rm -rf "$NEXUS_INSTALL_PATH" "$NEXUS_DATA_DIR"
  sudo rm -f "$INSTALL_DIR/$NEXUS_ARCHIVE"

  echo "✅ Nexus completely removed from the system."
}

case "$ACTION" in
  install)
    install_nexus
    ;;
  remove)
    remove_nexus
    ;;
  *)
    echo "❗ Usage: $0 {install|remove}"
    exit 1
    ;;
esac

