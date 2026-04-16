#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UPDATE_SCRIPT="$SCRIPT_DIR/update.sh"
LOG_FILE="/var/log/pokedex-update.log"
CRON_SCHEDULE="0 4 * * 0"  # Every Sunday at 4 AM

usage() {
  echo "Usage: $0 [--schedule CRON_EXPR] [--log PATH]"
  echo
  echo "Installs a cron job that pulls the latest code, rebuilds, and redeploys."
  echo
  echo "Options:"
  echo "  --schedule  Cron expression (default: '0 4 * * 0' = Sundays 4 AM)"
  echo "  --log       Log file path (default: /var/log/pokedex-update.log)"
  echo
  echo "Examples:"
  echo "  $0                          # Weekly on Sunday at 4 AM"
  echo "  $0 --schedule '0 4 * * *'   # Daily at 4 AM"
  echo "  $0 --schedule '0 */12 * * *' # Every 12 hours"
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --schedule) CRON_SCHEDULE="$2"; shift 2 ;;
    --log)      LOG_FILE="$2"; shift 2 ;;
    --help|-h)  usage ;;
    *)          echo "Unknown option: $1"; usage ;;
  esac
done

# Detect deployment mode
if command -v docker &>/dev/null && [ -f "$SCRIPT_DIR/Dockerfile" ]; then
  MODE="docker"
elif command -v mix &>/dev/null; then
  MODE="mix"
else
  echo "Error: Neither docker nor mix found in PATH."
  echo "Install one of them and try again."
  exit 1
fi

echo "Detected deployment mode: $MODE"
echo "Project directory: $SCRIPT_DIR"
echo "Cron schedule: $CRON_SCHEDULE"
echo "Log file: $LOG_FILE"

# Generate the update script
cat > "$UPDATE_SCRIPT" << 'OUTER'
#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="PLACEHOLDER_REPO_DIR"
cd "$REPO_DIR"

echo "=== Pokedex update started at $(date -Iseconds) ==="

git fetch origin
LOCAL=$(git rev-parse HEAD)
REMOTE=$(git rev-parse origin/main 2>/dev/null || git rev-parse origin/master)

if [ "$LOCAL" = "$REMOTE" ]; then
  echo "Already up to date ($LOCAL), skipping rebuild."
  echo "=== Update finished at $(date -Iseconds) ==="
  exit 0
fi

echo "Updating $LOCAL -> $REMOTE"
git pull --ff-only

OUTER

if [ "$MODE" = "docker" ]; then
  cat >> "$UPDATE_SCRIPT" << 'EOF'
CONTAINER_NAME="${POKEDEX_CONTAINER_NAME:-pokedex}"
IMAGE_NAME="${POKEDEX_IMAGE_NAME:-pokedex:latest}"

echo "Building Docker image..."
docker build -t "$IMAGE_NAME" .

echo "Restarting container..."
docker stop "$CONTAINER_NAME" 2>/dev/null || true
docker rm "$CONTAINER_NAME" 2>/dev/null || true
docker run -d \
  --name "$CONTAINER_NAME" \
  --restart unless-stopped \
  -p "${POKEDEX_PORT:-4000}:4000" \
  -e SECRET_KEY_BASE="${SECRET_KEY_BASE:?Set SECRET_KEY_BASE env var}" \
  -e PHX_SERVER=true \
  -e PHX_HOST="${PHX_HOST:-localhost}" \
  -e DATABASE_URL="${DATABASE_URL:-}" \
  "$IMAGE_NAME"

docker image prune -f

EOF
else
  cat >> "$UPDATE_SCRIPT" << 'EOF'
export MIX_ENV=prod

echo "Installing dependencies..."
mix deps.get --only prod

echo "Seeding data..."
mix pokemon.seed

echo "Building release..."
mix assets.deploy
mix release --overwrite

echo "Restarting service..."
sudo systemctl restart pokedex

EOF
fi

cat >> "$UPDATE_SCRIPT" << 'EOF'
echo "=== Update finished at $(date -Iseconds) ==="
EOF

sed -i "s|PLACEHOLDER_REPO_DIR|$SCRIPT_DIR|g" "$UPDATE_SCRIPT"
chmod +x "$UPDATE_SCRIPT"
echo "Created $UPDATE_SCRIPT"

# Install the cron job
CRON_LINE="$CRON_SCHEDULE $UPDATE_SCRIPT >> $LOG_FILE 2>&1"
CRON_MARKER="# pokedex-auto-update"

# Remove any existing pokedex cron entry, then add the new one
( crontab -l 2>/dev/null | grep -v "$CRON_MARKER" || true
  echo "$CRON_LINE $CRON_MARKER"
) | crontab -

echo "Installed cron job:"
echo "  $CRON_LINE"
echo
echo "Verify with: crontab -l"
echo "Logs will be written to: $LOG_FILE"
echo
echo "To remove: crontab -l | grep -v pokedex-auto-update | crontab -"
