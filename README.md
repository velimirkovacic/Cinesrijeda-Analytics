# Cinesrijeda Analytics

Cinesrijeda Analytics is a PostgreSQL and dbt analytics pipeline for transforming Cinesrijeda film, projection, proposer, and rating data into reporting models for Metabase.

It extracts selected tables from a source PostgreSQL database into a separate analytics database, builds Bronze, Silver, and Gold model layers, and stores reusable SQL definitions for analytics questions.

## Project overview

The upstream source is the [Cinesrijeda WebApp](https://cinesrijeda.velimir-kovacic.from.hr), a Django and React application for managing films, ratings, proposals, and themes. This repository reads its PostgreSQL data and builds the analytics pipeline separately. Metabase is the reporting interface configured by the Compose file in `metabase/`.

At a high level:

```mermaid
flowchart LR
    A[Source PostgreSQL<br/>public schema] -->|Read-only snapshot| B[Python extractor]
    B -->|Transactional full refresh| C[Analytics PostgreSQL<br/>raw schema]
    C --> D[dbt Bronze]
    D --> E[dbt Silver]
    E --> F[dbt Gold]
    F --> G[Metabase and SQL definitions]
```

The extractor reads a fixed list of source tables. It discovers their columns and primary/foreign-key relationships at runtime, adds an extraction timestamp, and writes the results into the analytics database. The source transaction is read-only and uses a repeatable-read snapshot. The destination refresh is transactional.

The dbt project builds incremental merge models in three layers:

- **Bronze**: source-shaped models with extraction and change timestamps.
- **Silver**: cleaned dimensions, bridge tables, and facts.
- **Gold**: reporting dimensions and facts, including projections, ratings, and rating correlations.

The extractor excludes the `auth_user.password` column. Review the other user-related columns and the permissions governing the source data before sharing outputs or granting access to the analytics database.

## Features

- Extracts ten configured source tables: users, countries, films, film-country links, laws, lawsuits, proposers, propositions, ratings, and themes.
- Checks that the source connection is read-only and uses one consistent database snapshot.
- Streams source rows in batches of 1,000 into PostgreSQL.
- Creates raw tables and in-scope primary and foreign keys from source metadata.
- Records extraction run status, row counts, timestamps, and failure messages in `raw._extraction_log`.
- Refreshes the selected raw tables in one destination transaction.
- Builds Bronze, Silver, and Gold dbt models with incremental merge logic.
- Includes model documentation and dbt data tests, plus a singular assertion for film-country weights.
- Provides SQL definitions for Metabase analyses such as film lists, rating comparisons, country distribution, and rating correlation.

## Technologies and tools

- **PostgreSQL 17** for the analytics database (as configured in Compose).
- **Python** with `psycopg` and `python-dotenv` for extraction.
- **dbt Core** with the PostgreSQL adapter for transformations.
- **dbt-utils 1.4.1**, declared in `dbt/packages.yml`.
- **Docker Compose** for PostgreSQL and Metabase service configuration.
- **Metabase** for reporting and exploration.

The repository does not pin Python, dbt Core, or the PostgreSQL adapter versions.

## Architecture and project structure

```text
.
├── dbt/
│   ├── macros/                 # Incremental merge and timestamp helpers
│   ├── models/
│   │   ├── bronze/             # Source-shaped models and source definitions
│   │   ├── silver/             # Cleaned dimensions, bridges, and facts
│   │   └── gold/               # Reporting dimensions, bridges, and facts
│   ├── tests/                  # Singular dbt data tests
│   ├── dbt_project.yml
│   ├── packages.yml
│   └── package-lock.yml
├── extractor/
│   └── src/main.py             # PostgreSQL extraction and refresh process
├── metabase/
│   ├── docker-compose.yml      # Metabase service configuration
│   └── table_definitions/      # SQL definitions for reporting questions
├── postgres/
│   └── docker-compose.yml      # Analytics PostgreSQL service
└── .gitignore
```

The extractor writes the raw source tables to the `raw` schema. dbt reads those tables and writes models to the `bronze`, `silver`, and `gold` schemas. The custom dbt schema macro uses each model layer's schema name directly.

## Screenshots

The dashboard below shows examples of the Metabase reports backed by the Gold models.

![Cinesrijeda Analytics Metabase dashboard](docs/images/metabase-dashboard.png)

## Installation and configuration

### Prerequisites

- Docker with the Docker Compose plugin.
- Python and pip.
- dbt Core and the dbt PostgreSQL adapter.
- Network access and read-only credentials for the source PostgreSQL database.
- A PostgreSQL target database for analytics.

### Start the analytics PostgreSQL database

Create `postgres/.env` with local database settings:

```dotenv
POSTGRES_DB=cinesrijeda_analytics
POSTGRES_USER=replace_with_local_db_user
POSTGRES_PASSWORD=replace_with_a_local_password
```

Start the service from the repository root:

```bash
docker compose -f postgres/docker-compose.yml up -d
```

The database is mapped to `127.0.0.1:5433` on the host. The Compose file uses a named Docker volume for its data.

### Install the extractor dependencies

The repository does not include a Python dependency manifest. Install the libraries imported by the extractor:

```bash
python -m venv .venv
# macOS or Linux
source .venv/bin/activate
# Windows PowerShell
# .venv\Scripts\Activate.ps1

python -m pip install psycopg[binary] python-dotenv
```

### Configure the extractor

Create `extractor/.env`. The extractor requires both a source and target set of connection variables:

```dotenv
SOURCE_HOST=replace_with_source_host
SOURCE_PORT=5432
SOURCE_DB=replace_with_source_database
SOURCE_USER=replace_with_read_only_user
SOURCE_PASSWORD=replace_with_source_password

TARGET_HOST=127.0.0.1
TARGET_PORT=5433
TARGET_DB=cinesrijeda_analytics
TARGET_USER=replace_with_local_db_user
TARGET_PASSWORD=replace_with_a_local_password
```

Use a source account with read-only permissions. Do not commit this file or put real credentials in the README. The repository's `.gitignore` excludes `.env` files.

### Configure dbt

Install dbt Core and the PostgreSQL adapter in the active Python environment:

```bash
python -m pip install dbt-core dbt-postgres
```

Then create a dbt profile in `~/.dbt/profiles.yml` (or set `DBT_PROFILES_DIR` to the directory containing it).

The project expects a profile named `cinesrijeda_analytics`. This example uses the target database variables from `extractor/.env`:

```yaml
cinesrijeda_analytics:
  target: dev
  outputs:
    dev:
      type: postgres
      host: "{{ env_var('TARGET_HOST') }}"
      port: "{{ env_var('TARGET_PORT') | int }}"
      user: "{{ env_var('TARGET_USER') }}"
      password: "{{ env_var('TARGET_PASSWORD') }}"
      dbname: "{{ env_var('TARGET_DB') }}"
      schema: analytics
      threads: 4
```

Ensure the variables referenced by the profile are available in the shell that runs dbt. The extractor reads `extractor/.env` itself; dbt does not automatically load that file.

Install the dbt package declared by the project:

```bash
cd dbt
dbt deps
```

## Running the project

Run commands from the repository root unless noted otherwise.

### Extract source data

After PostgreSQL is running and `extractor/.env` is configured:

```bash
python extractor/src/main.py
```

The extractor performs a full refresh of the configured raw tables. It requires the destination database to exist and be reachable.

### Build the dbt models

```bash
cd dbt
dbt debug
dbt run
```

Run dbt tests after building the models:

```bash
dbt test
```

The project also configures source freshness checks using `_extracted_at`:

```bash
dbt source freshness
```

### Run Metabase

The Metabase Compose configuration is optional and is not fully self-contained in this repository. It expects:

- The image `metabase-dark-scrollbars:v0.65.3.4` to already exist locally; Compose is configured with `pull_policy: never`.
- The external Docker networks `cinesrijeda-analytics-net` and `cinesrijeda-smtp-relay`.
- A `metabase/.env` file with `MB_DB_PASS` and any Metabase application settings required for the deployment.

When those dependencies are available, start it with:

```bash
docker compose -f metabase/docker-compose.yml up -d
```

The service binds to localhost port 3000.

## Environment variables

| File | Variables | Purpose |
| --- | --- | --- |
| `postgres/.env` | `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Initialize the local analytics PostgreSQL container. |
| `extractor/.env` | `SOURCE_HOST`, `SOURCE_PORT`, `SOURCE_DB`, `SOURCE_USER`, `SOURCE_PASSWORD`; `TARGET_HOST`, `TARGET_PORT`, `TARGET_DB`, `TARGET_USER`, `TARGET_PASSWORD` | Connect the extractor to source and target PostgreSQL databases. |
| `~/.dbt/profiles.yml` | Profile values shown above, commonly sourced from `TARGET_*` environment variables | Configure dbt's PostgreSQL connection. |
| `metabase/.env` | `MB_DB_PASS` plus deployment-specific Metabase settings | Configure the Metabase application database and container. |

Keep all real credentials out of version control. The checked-in repository does not include example environment files.

## Testing

The repository includes dbt schema tests and one singular SQL test at `dbt/tests/assert_film_country_weights_sum_to_one.sql`. Run the dbt test suite from the `dbt/` directory:

```bash
dbt test
```

The extractor does not currently have a checked-in automated Python test suite.

## Future improvements

- Add a Python dependency file and pin supported Python and dbt versions.
- Add an example dbt profile and sanitized environment templates.
- Add automated tests for extractor behavior and failure handling.
- Add Metabase screenshots or dashboard exports when they are available.
- Document the process used to build or obtain the custom Metabase image and provision its external networks.

## Author

**velimirkovacic** — [GitHub profile](https://github.com/velimirkovacic)
