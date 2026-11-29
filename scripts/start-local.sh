#!/usr/bin/env bash

compose=(docker compose --env-file env_files/.env -f "$1")
services=$("${compose[@]}" config --services) || exit 1
settings=$("${compose[@]}" config --environment) || exit 1

apps=()
infrastructure=()
init_rustfs=false
while IFS= read -r service; do
    case "$service" in
        sales|notifications)
            if ! command -v java >/dev/null && [[ ! -x "${JAVA_HOME:-}/bin/java" ]]; then
                echo "[ERROR] JDK 21 is required to run $service on the host."
                exit 1
            fi
            apps+=("$service")
            ;;
        tickets)
            if ! command -v cargo >/dev/null; then
                echo "[ERROR] Cargo is required to run Tickets on the host."
                exit 1
            fi
            apps+=("$service")
            ;;
        rustfs-init) init_rustfs=true ;;
        ?*) infrastructure+=("$service") ;;
    esac
done <<< "$services"

# Free the application ports when switching from containers to host processes.
if ((${#apps[@]})); then
    "${compose[@]}" stop "${apps[@]}" || exit 1
fi
if ((${#infrastructure[@]})); then
    "${compose[@]}" up -d --no-build --wait --wait-timeout 120 "${infrastructure[@]}" || exit 1
fi
if "$init_rustfs"; then
    "${compose[@]}" run --rm -T --no-deps rustfs-init || exit 1
fi

while IFS= read -r setting; do
    case "$setting" in
        SALES_*=*|TICKETS_*=*|NOTIFICATIONS_*=*|RABBITMQ_*=*|RUSTFS_*=*|OUTBOX_POLL_DELAY_MS=*)
            export "$setting"
            ;;
    esac
done <<< "$settings"

if ((${#apps[@]} == 0)); then
    exit 0
fi

# Give each app its own process group so Ctrl+C also stops its child processes.
set -m
app_pids=()
stop_apps() {
    local pid
    for pid in "${app_pids[@]}"; do
        kill -TERM -- "-$pid" 2>/dev/null || true
    done
}
trap stop_apps EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "Starting ${apps[*]} on the host. Press Ctrl+C to stop the apps."
for app in "${apps[@]}"; do
    (
        cd "repositories/$app" || exit 1
        case "$app" in
            sales|notifications) exec sh ./gradlew --no-daemon bootRun ;;
            tickets) exec cargo run ;;
        esac
    ) </dev/null &
    app_pids+=("$!")
done
wait "${app_pids[@]}"
