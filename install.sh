#!/bin/bash
set -e

APP_NAME=flaskapp
APP_DIR=/home/$USER/flaskapp
APP_REPO=https://github.com/clinton-pillay7/dummyflaskapp/archive/refs/heads/main.zip
VENV_DIR=$APP_DIR/venv
GUNICORN_SOCKET=127.0.0.1:5000

echo "=== System update ==="
sudo apt-get update -y
sudo apt-get install -y software-properties-common
sudo add-apt-repository universe -y
sudo apt-get update -y

echo "=== Install system dependencies ==="
sudo apt-get install -y \
  python3 \
  python3-pip \
  python3-venv \
  unzip \
  nginx

echo "=== Create application directory ==="
sudo mkdir -p $APP_DIR
sudo chown -R $USER:$USER $APP_DIR

echo "=== Download application ==="
cd $APP_DIR
if [ ! -f app.zip ]; then
  wget -O app.zip $APP_REPO
fi

if [ ! -d dummyflaskapp-main ]; then
  unzip app.zip
fi

cd dummyflaskapp-main

echo "=== Create virtual environment ==="
if [ ! -d "$VENV_DIR" ]; then
  python3 -m venv $VENV_DIR
fi

source $VENV_DIR/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
pip install gunicorn
deactivate

echo "=== Create Gunicorn systemd service ==="
sudo tee /etc/systemd/system/$APP_NAME.service > /dev/null <<EOF
[Unit]
Description=Gunicorn service for $APP_NAME
After=network.target

[Service]
User=$USER
Group=www-data
WorkingDirectory=$APP_DIR/dummyflaskapp-main
Environment="PATH=$VENV_DIR/bin"
ExecStart=$VENV_DIR/bin/gunicorn \
  --workers 3 \
  --bind $GUNICORN_SOCKET \
  app:app

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reexec
sudo systemctl daemon-reload
sudo systemctl enable $APP_NAME
sudo systemctl restart $APP_NAME

echo "=== Configure NGINX ==="
sudo tee /etc/nginx/sites-available/$APP_NAME > /dev/null <<EOF
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://$GUNICORN_SOCKET;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

sudo ln -sf /etc/nginx/sites-available/$APP_NAME /etc/nginx/sites-enabled/$APP_NAME
sudo rm -f /etc/nginx/sites-enabled/default

echo "=== Test and reload NGINX ==="
sudo nginx -t
sudo systemctl restart nginx

echo "=== Deployment complete ==="
echo "Check status with:"
echo "  systemctl status $APP_NAME"
echo "  journalctl -u $APP_NAME -f"
