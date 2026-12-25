# Ticketing Configuration

Centralized repository for setting up and managing the local Ticketing development and testing environments.

It provides scripts and Docker Compose configurations to clone the microservice repositories and run different combinations of services locally.

## Repository Structure

```text
configuration/
│
├── docker_composes/
│   ├── sales_rabbitmq.yaml
│   └── sales_rabbitmq.repos
│
├── env_files/
│   └── .env.example.sales_rabbitmq
│
├── keycloak/
│   └── realm.json
│
├── repositories/
│   ├── sales/
│   ├── rabbitMQ/
│   ├── tickets/
│   └── notifications/
│
├── scripts/
│   ├── setup.bat
│   └── setup.sh
│
├── .env.example
├── .gitignore
└── README.md
```

### Directories

- **`docker_composes/`**: Contains the Docker Compose configurations for the different local environments. Each configuration combines the Compose files of the required microservices using Docker Compose `include`. Each configuration can have an optional `.repos` file listing the repositories it requires (see below).
- **`env_files/`**: Contains environment configuration examples for each testing environment. Each example combines the variables required by the microservices included in that environment.
- **`keycloak/`**: Contains the Keycloak realm imported at start-up.
- **`repositories/`**: Contains the microservice repositories cloned from the GitHub organization.
- **`scripts/`**: Contains the setup scripts: `setup.bat` for Windows and `setup.sh` for Linux and macOS. Both behave identically.

## Prerequisites

- [Git](https://git-scm.com/)
- [Docker](https://www.docker.com/) (Docker Desktop on Windows and macOS) with Docker Compose v2

## Configuration

The repository uses two levels of environment configuration.

### Main environment

The root `.env` file contains the GitHub organization and the list of repositories to clone.

Example:

```dotenv
GITHUB_ORG=your-github-organization
REPOSITORIES=rabbitMQ, sales, tickets, notifications
```

Create it by copying the root `.env.example` and filling in the required values.

### Local environment

The `env_files/` directory contains the environment configurations used by the Docker Compose environments.

Each environment has its own example file containing the combined variables required by its microservices.

For example, to configure the `sales_rabbitmq` environment:

1. Copy the corresponding example file.
2. Name the resulting file `.env`.
3. Configure the required variables.

The resulting file must be located at:

```text
env_files/.env
```

## Docker Compose Environments

Each file inside `docker_composes/` represents a local environment.

Instead of duplicating service configurations, these files include the original Docker Compose files maintained by the individual microservice repositories.

Example: `docker_composes/sales_rabbitmq.yaml`

```yaml
name: sales_rabbitmq

include:
  - path: ../repositories/sales/docker-compose.yaml
    env_file: ../env_files/.env
  - path: ../repositories/rabbitMQ/docker-compose.yml
    env_file: ../env_files/.env
```

This approach allows multiple microservices to be started together while keeping their individual Docker Compose configurations independent.

### Available environments

| Compose file | Env example (copy to `env_files/.env`) | Services |
|---|---|---|
| `keycloak.yaml` | `.env.example.keycloak` | Keycloak only |
| `sales_rabbitmq.yaml` | `.env.example.sales_rabbitmq` | Sales, RabbitMQ |
| `tickets_rabbitmq.yaml` | `.env.example.tickets_rabbitmq` | Tickets, RabbitMQ |
| `tickets_rabbitmq_sales.yaml` | `.env.example.tickets_sales_rabbitmq` | Tickets, Sales, RabbitMQ |
| `tickets_rabbitmq_sales_notifications.yaml` | `.env.example.tickets_sales_notifications_rabbitmq` | Tickets, Sales, Notifications, RabbitMQ |

Every environment also starts Keycloak on port `8180` (see [Authentication](#authentication-keycloak)).

Notifications adds its PostgreSQL on port `5434` and its pgAdmin on port `5052`.

The full environment includes the Sales, Tickets and Notifications applications. Copy
`env_files/.env.example.tickets_sales_notifications_rabbitmq` to `env_files/.env`
and configure it before starting. The default application ports are 8080, 8081
and 8082 respectively. **Start dev environment** runs the apps on the host with the addresses in
that file. In container mode, the apps use the service names and internal ports
on the Docker network.
Keep `RUSTFS_BUCKET=ticket-qr`: the Tickets infrastructure creates that bucket.

All four repositories must be present under `repositories/`. Use the clone option
in the setup menu if any are missing. To build and start the full environment in
containers, choose **3. Build and start** or run the following from the configuration
root:

```bash
docker compose -f docker_composes/tickets_rabbitmq_sales_notifications.yaml up -d --build
```

The first build can take several minutes. To inspect the services and their logs:

```bash
docker compose -f docker_composes/tickets_rabbitmq_sales_notifications.yaml ps
docker compose -f docker_composes/tickets_rabbitmq_sales_notifications.yaml logs -f
```

### Authentication (Keycloak)

At start-up Keycloak imports the `ticketing` realm from `keycloak/realm.json`: roles, clients and
test users. The admin console is at <http://localhost:8180>, with the `KEYCLOAK_ADMIN_*` credentials
of `env_files/.env`.

| User | Role | Notes |
|---|---|---|
| `anna` | `CUSTOMER` | Owns the `PENDING_PAYMENT` order of the Sales seed data |
| `ben` | `CUSTOMER` | Owns the `PAID` order of the Sales seed data |
| `oscar` | `ORGANIZER` | |
| `gaia` | `GATE_STAFF` | |

All test users share the password `KEYCLOAK_TEST_USERS_PASSWORD`. To get an access token (valid for
5 minutes), use the `ticketing-test` client, which exists for local development only:

```bash
curl -s http://localhost:8180/realms/ticketing/protocol/openid-connect/token \
  -d grant_type=password -d client_id=ticketing-test \
  -d client_secret=ticketing-test-dev-secret \
  -d username=anna -d password=ticketing-demo
```

What the services must check in the token:

| Claim | Value |
|---|---|
| `iss` | `http://localhost:8180/realms/ticketing`, in containers too |
| `aud` | `ticketing-api` |
| `sub` | ID of the user |
| `realm_access.roles` | `CUSTOMER`, `ORGANIZER` or `GATE_STAFF` |

The signing keys are at `<base>/realms/ticketing/protocol/openid-connect/certs`, where `<base>` is
`http://localhost:8180` on the host and `http://keycloak:8080` in containers.

An existing realm is not imported again: after a change to `realm.json`, stop the environment and
start it again. Changes made in the admin console are lost at that point.

### Adding a new environment

1. Create a new `.yaml` (or `.yml`) file in `docker_composes/`.
2. Optionally create a `.repos` file with the same name (see below).

No script changes are needed: the scripts scan `docker_composes/` every time and list every environment they find.

### Required repositories (`.repos`)

A `.repos` file with the same name as a Compose file declares which repositories that environment needs. It contains a single line of space-separated repository names.

Example: `docker_composes/sales_rabbitmq.repos`

```text
sales rabbitMQ
```

Before starting an environment, the scripts check that each listed repository has been cloned. If the `.repos` file does not exist, the check is skipped.

## Usage

Run the setup script from any location. It automatically finds the project root by looking for the `docker_composes/` folder in the script's parent directories.

**Windows:**

```bat
scripts\setup.bat
```

**Linux / macOS:**

```bash
chmod +x scripts/setup.sh
./scripts/setup.sh
```

### Main menu

The menu is built dynamically. Every Compose file found in `docker_composes/` is listed as a numbered entry, followed by the two global actions. For example, with one environment:

```text
1. sales_rabbitmq.yaml

2. Clone all repositories
3. Stop everything (removes containers AND volumes)

0. Exit
```

The numbers of the global actions shift as environments are added.

| Option | Description |
|---|---|
| `1..N` | Select an environment and open its menu |
| `N+1` | Clone all configured repositories from GitHub |
| `N+2` | Stop all environments and remove containers and volumes |
| `0` | Exit |

### Environment menu

After selecting an environment:

| Option | Description |
|---|---|
| `1` | Start the apps on the host for local development, with their infrastructure in Docker |
| `2` | Stop the environment and remove its containers and volumes |
| `3` | Build the application images and start the full environment in Docker |
| `4` | Start the full environment in Docker using only images already available locally |
| `0` | Back to the main menu |

### Clone all repositories

The script reads the root `.env` file, creates the `repositories/` directory if necessary, and clones all configured repositories.

Already cloned repositories are skipped.

### Start an environment

The script checks that:

- Docker is running.
- `env_files/.env` exists.
- The Compose file exists.
- All repositories listed in the `.repos` file (if present) have been cloned.

**1. Start dev environment** runs Sales and Notifications with the Gradle wrapper (`bootRun`,
requires JDK 21) and Tickets with `cargo run` (requires Rust and Cargo). It starts
the infrastructure first and stops any application containers from the same stack
to free their ports. The applications get their host settings from `env_files/.env`.
On macOS and Linux, press Ctrl+C to stop the local apps. On Windows each app opens
in its own terminal. Stop the local apps before switching to container mode.

For container mode, choose **3. Build and start** to build the apps from source,
or **4. Start from images** once all application and infrastructure images are
available in Docker. The two options use these commands:

```bash
docker compose -f docker_composes/<environment>.yaml up -d --build
docker compose -f docker_composes/<environment>.yaml up -d --no-build --pull never
```

### Stop an environment

After confirmation, the script executes:

```bash
docker compose -f docker_composes/<environment>.yaml down -v --remove-orphans
```

### Stop everything

After confirmation, the script executes `docker compose down -v --remove-orphans` for every YAML configuration inside `docker_composes/`.

**Warning:** Both stop operations remove containers, networks and persistent volumes. All stored data, including database contents and RabbitMQ data, will be lost.

## Line endings

Files mounted into containers (for example shell scripts such as RabbitMQ's `entrypoint.sh`) must use LF line endings. With CRLF, the container shell fails with errors like `Illegal option -`.

On Windows, Git may convert files to CRLF on clone (`core.autocrlf=true`). To avoid this, every microservice repository must contain a `.gitattributes` file that forces LF:

```text
* text=auto
*.sh       text eol=lf
*.conf     text eol=lf
*.template text eol=lf
*.json     text eol=lf
*.yaml     text eol=lf
*.yml      text eol=lf
```

This takes precedence over the local Git configuration, so it works on any machine. Apply it to existing files with:

```bash
git add --renormalize .
git commit -m "Force LF line endings"
```

To check the line endings of a cloned repository, run `git ls-files --eol`: the `w/` column must be `w/lf` for the files mounted into containers.

## Troubleshooting

| Problem | Cause and fix |
|---|---|
| `docker_composes\ folder not found` | The script could not find `docker_composes/` in any parent directory. Check that the folder exists and that the script is inside the project. |
| `No compose files found` | `docker_composes/` has no `.yaml` or `.yml` files. |
| `env_files/.env not found` | Copy the example file from `env_files/` and name it `.env`. |
| `Repository ... not found` | Run **Clone all repositories** first. |
| Container fails with `Illegal option -` | A script has CRLF line endings. See [Line endings](#line-endings). |
| `bash\r` or `$'\r': command not found` on Linux/macOS | `setup.sh` was saved with CRLF. Run `sed -i 's/\r$//' scripts/setup.sh` (on macOS: `sed -i '' 's/\r$//' scripts/setup.sh`). |
