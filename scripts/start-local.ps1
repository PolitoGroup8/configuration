param([Parameter(Mandatory = $true)][string]$ComposeFile)

$ErrorActionPreference = 'Stop'
$composeArgs = @('compose', '--env-file', 'env_files/.env', '-f', $ComposeFile)
$services = @(& docker @composeArgs config --services)
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$settings = @(& docker @composeArgs config --environment)
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apps = @($services | Where-Object { $_ -in @('sales', 'tickets', 'notifications') })
$infrastructure = @($services | Where-Object { $_ -notin $apps -and $_ -ne 'rustfs-init' })
if ('tickets' -in $apps -and -not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    throw 'Cargo is required to run Tickets on the host.'
}
if ('sales' -in $apps -or 'notifications' -in $apps) {
    if (-not (Get-Command java -ErrorAction SilentlyContinue) -and
        -not ($env:JAVA_HOME -and (Test-Path "$env:JAVA_HOME/bin/java.exe"))) {
        throw 'JDK 21 is required to run Sales and Notifications on the host.'
    }
}

# Free the application ports when switching from containers to host processes.
if ($apps.Count) {
    & docker @composeArgs stop @apps
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
if ($infrastructure.Count) {
    & docker @composeArgs up -d --no-build --wait --wait-timeout 120 @infrastructure
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
if ('rustfs-init' -in $services) {
    & docker @composeArgs run --rm -T --no-deps rustfs-init
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

foreach ($setting in $settings) {
    if ($setting -match '^((?:SALES_|TICKETS_|NOTIFICATIONS_|RABBITMQ_|RUSTFS_)\w+|OUTBOX_POLL_DELAY_MS)=(.*)$') {
        [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
    }
}

foreach ($app in $apps) {
    $command = if ($app -eq 'tickets') { 'cargo run' } else { '.\gradlew.bat --no-daemon bootRun' }
    $directory = (Resolve-Path "repositories/$app").Path
    Write-Host "Starting $app in a local terminal. Close that terminal to stop it."
    Start-Process -FilePath $env:ComSpec -ArgumentList "/d /k $command" -WorkingDirectory $directory
}
