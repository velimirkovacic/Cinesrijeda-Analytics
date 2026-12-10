
#!/usr/bin/env python3

"""
Cinesrijeda PostgreSQL extractor

Source:
    cinesrijeda_prod.public

Destination:
    cinesrijeda_analytics.raw

Features:
    - Configuration-driven table selection
    - Automatic source column/type discovery
    - Automatic primary and in-scope foreign key creation
    - auth_user.password excluded
    - _extracted_at added to every extracted table
    - Extraction history in raw._extraction_log
    - Consistent read-only source snapshot
    - Transactional destination full refresh
"""

import os
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

import psycopg
from psycopg import sql
from dotenv import load_dotenv


# ---------------------------------------------------------
# 1. CONFIGURATION
# ---------------------------------------------------------

ROOT = Path(__file__).resolve().parents[2]
load_dotenv(ROOT / "extractor" / ".env")

SOURCE_SCHEMA = "public"
TARGET_SCHEMA = "raw"

# Add new tables here.
# The extractor discovers their columns and relationships automatically.
TABLES = [
    "auth_user",
    "data_country",
    "data_film",
    "data_law",
    "data_proposer",
    "data_theme",
    "data_filmcountry",
    "data_lawsuit",
    "data_proposition",
    "data_rating",
]

# Exclude sensitive or unwanted columns here.
EXCLUDED_COLUMNS = {
    "auth_user": ["password"],
}

METADATA_COLUMN = "_extracted_at"
LOG_TABLE = "_extraction_log"
BATCH_SIZE = 1000


# ---------------------------------------------------------
# 2. CONNECTION CONFIGURATION
# ---------------------------------------------------------

def get_config(prefix):
    required = ["HOST", "PORT", "DB", "USER", "PASSWORD"]

    missing = [
        f"{prefix}_{key}"
        for key in required
        if not os.getenv(f"{prefix}_{key}")
    ]

    if missing:
        raise RuntimeError(
            "Missing environment variables: " + ", ".join(missing)
        )

    return {
        "host": os.environ[f"{prefix}_HOST"],
        "port": int(os.environ[f"{prefix}_PORT"]),
        "dbname": os.environ[f"{prefix}_DB"],
        "user": os.environ[f"{prefix}_USER"],
        "password": os.environ[f"{prefix}_PASSWORD"],
        "connect_timeout": 10,
        "application_name": "cinesrijeda_extractor",
    }


# ---------------------------------------------------------
# 3. SOURCE METADATA
# ---------------------------------------------------------

def get_columns(source, table):
    query = """
        SELECT
            a.attname,
            pg_catalog.format_type(a.atttypid, a.atttypmod),
            a.attnotnull
        FROM pg_catalog.pg_attribute a
        JOIN pg_catalog.pg_class c
            ON c.oid = a.attrelid
        JOIN pg_catalog.pg_namespace n
            ON n.oid = c.relnamespace
        WHERE n.nspname = %s
          AND c.relname = %s
          AND c.relkind IN ('r', 'p')
          AND a.attnum > 0
          AND NOT a.attisdropped
        ORDER BY a.attnum
    """

    with source.cursor() as cur:
        cur.execute(query, (SOURCE_SCHEMA, table))
        rows = cur.fetchall()

    if not rows:
        raise RuntimeError(
            f"Source table {SOURCE_SCHEMA}.{table} does not exist."
        )

    excluded = set(EXCLUDED_COLUMNS.get(table, []))

    columns = [
        {
            "name": name,
            "type": data_type,
            "not_null": not_null,
        }
        for name, data_type, not_null in rows
        if name not in excluded
    ]

    if not columns:
        raise RuntimeError(f"No columns selected for {table}.")

    if METADATA_COLUMN in {c["name"] for c in columns}:
        raise RuntimeError(
            f"{table} already contains reserved column {METADATA_COLUMN}."
        )

    return columns


def get_constraints(source, table):
    query = """
        SELECT
            con.conname,
            con.contype,
            ARRAY(
                SELECT att.attname
                FROM unnest(con.conkey)
                    WITH ORDINALITY AS k(attnum, ord)
                JOIN pg_attribute att
                    ON att.attrelid = con.conrelid
                   AND att.attnum = k.attnum
                ORDER BY k.ord
            ) AS source_columns,
            ref_ns.nspname AS referenced_schema,
            ref.relname AS referenced_table,
            ARRAY(
                SELECT att.attname
                FROM unnest(con.confkey)
                    WITH ORDINALITY AS k(attnum, ord)
                JOIN pg_attribute att
                    ON att.attrelid = con.confrelid
                   AND att.attnum = k.attnum
                ORDER BY k.ord
            ) AS referenced_columns
        FROM pg_constraint con
        JOIN pg_class src
            ON src.oid = con.conrelid
        JOIN pg_namespace src_ns
            ON src_ns.oid = src.relnamespace
        LEFT JOIN pg_class ref
            ON ref.oid = con.confrelid
        LEFT JOIN pg_namespace ref_ns
            ON ref_ns.oid = ref.relnamespace
        WHERE src_ns.nspname = %s
          AND src.relname = %s
          AND con.contype IN ('p', 'f')
        ORDER BY con.conname
    """

    with source.cursor() as cur:
        cur.execute(query, (SOURCE_SCHEMA, table))
        return cur.fetchall()


# ---------------------------------------------------------
# 4. CREATE EXTRACTION LOG
# ---------------------------------------------------------

def create_log_table(target):
    target.execute(
        sql.SQL("CREATE SCHEMA IF NOT EXISTS {}").format(
            sql.Identifier(TARGET_SCHEMA)
        )
    )

    target.execute(
        sql.SQL("""
            CREATE TABLE IF NOT EXISTS {}.{} (
                run_id UUID NOT NULL,
                table_name TEXT NOT NULL,
                started_at TIMESTAMPTZ NOT NULL,
                finished_at TIMESTAMPTZ,
                rows_extracted BIGINT,
                status TEXT NOT NULL,
                error_message TEXT,
                PRIMARY KEY (run_id, table_name),
                CHECK (
                    status IN ('running', 'success', 'failed')
                )
            )
        """).format(
            sql.Identifier(TARGET_SCHEMA),
            sql.Identifier(LOG_TABLE),
        )
    )


def start_log(target, run_id, started_at):
    with target.transaction():
        for table in TABLES:
            target.execute(
                sql.SQL("""
                    INSERT INTO {}.{} (
                        run_id,
                        table_name,
                        started_at,
                        status
                    )
                    VALUES (%s, %s, %s, 'running')
                """).format(
                    sql.Identifier(TARGET_SCHEMA),
                    sql.Identifier(LOG_TABLE),
                ),
                (run_id, table, started_at),
            )


def finish_log(target, run_id, results):
    with target.cursor() as cur:
        for table, count in results.items():
            cur.execute(
                sql.SQL("""
                    UPDATE {}.{}
                    SET finished_at = %s,
                        rows_extracted = %s,
                        status = 'success'
                    WHERE run_id = %s
                      AND table_name = %s
                """).format(
                    sql.Identifier(TARGET_SCHEMA),
                    sql.Identifier(LOG_TABLE),
                ),
                (
                    datetime.now(timezone.utc),
                    count,
                    run_id,
                    table,
                ),
            )


def fail_log(target, run_id, error):
    # This is deliberately a separate transaction.
    # It still records the failure if the data refresh rolled back.
    with target.transaction():
        target.execute(
            sql.SQL("""
                UPDATE {}.{}
                SET finished_at = %s,
                    status = 'failed',
                    error_message = %s
                WHERE run_id = %s
                  AND status = 'running'
            """).format(
                sql.Identifier(TARGET_SCHEMA),
                sql.Identifier(LOG_TABLE),
            ),
            (
                datetime.now(timezone.utc),
                str(error)[:4000],
                run_id,
            ),
        )


# ---------------------------------------------------------
# 5. CREATE RAW TABLES AND CONSTRAINTS
# ---------------------------------------------------------

def table_exists(target, table):
    result = target.execute(
        """
        SELECT EXISTS (
            SELECT 1
            FROM information_schema.tables
            WHERE table_schema = %s
              AND table_name = %s
        )
        """,
        (TARGET_SCHEMA, table),
    ).fetchone()

    return result[0]


def constraint_exists(target, table, constraint_name):
    result = target.execute(
        """
        SELECT EXISTS (
            SELECT 1
            FROM pg_constraint con
            JOIN pg_class c ON c.oid = con.conrelid
            JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = %s
              AND c.relname = %s
              AND con.conname = %s
        )
        """,
        (TARGET_SCHEMA, table, constraint_name),
    ).fetchone()

    return result[0]

def sync_table_columns(target, table, columns):
    existing = target.execute(
        """
        SELECT column_name
        FROM information_schema.columns
        WHERE table_schema = %s
          AND table_name = %s
        """,
        (TARGET_SCHEMA, table),
    ).fetchall()

    existing_columns = {row[0] for row in existing}

    for column in columns:
        if column["name"] not in existing_columns:
            target.execute(
                sql.SQL(
                    "ALTER TABLE {}.{} ADD COLUMN {} {}"
                ).format(
                    sql.Identifier(TARGET_SCHEMA),
                    sql.Identifier(table),
                    sql.Identifier(column["name"]),
                    sql.SQL(column["type"]),
                )
            )

            print(
                f"Added column raw.{table}.{column['name']}"
            )

def create_tables(source, target, metadata):
    # First create every table, so FK targets exist.
    for table in TABLES:
        if table_exists(target, table):
       	    sync_table_columns(target, table, metadata[table])
            continue

        definitions = []

        for column in metadata[table]:
            definition = sql.SQL("{} {}{}").format(
                sql.Identifier(column["name"]),
                sql.SQL(column["type"]),
                (
                    sql.SQL(" NOT NULL")
                    if column["not_null"]
                    else sql.SQL("")
                ),
            )
            definitions.append(definition)

        definitions.append(
            sql.SQL("{} TIMESTAMPTZ NOT NULL").format(
                sql.Identifier(METADATA_COLUMN)
            )
        )

        target.execute(
            sql.SQL("CREATE TABLE {}.{} ({})").format(
                sql.Identifier(TARGET_SCHEMA),
                sql.Identifier(table),
                sql.SQL(", ").join(definitions),
            )
        )

        print(f"Created raw.{table}")

    # Then add primary keys and relationships.
    for table in TABLES:
        constraints = get_constraints(source, table)

        for (
            name,
            kind,
            columns,
            ref_schema,
            ref_table,
            ref_columns,
        ) in constraints:

            # Avoid recreating existing constraints.
            if constraint_exists(target, table, name):
                continue

            if kind == "p":
                definition = sql.SQL("PRIMARY KEY ({})").format(
                    sql.SQL(", ").join(
                        sql.Identifier(c) for c in columns
                    )
                )

            elif kind == "f":
                # Only preserve FKs within our selected extraction set.
                if (
                    ref_schema != SOURCE_SCHEMA
                    or ref_table not in TABLES
                ):
                    continue

                # A foreign key referencing an excluded column cannot
                # be preserved in the raw schema.
                if any(
                    col in EXCLUDED_COLUMNS.get(ref_table, [])
                    for col in ref_columns
                ):
                    continue

                definition = sql.SQL(
                    "FOREIGN KEY ({}) REFERENCES {}.{} ({})"
                ).format(
                    sql.SQL(", ").join(
                        sql.Identifier(c) for c in columns
                    ),
                    sql.Identifier(TARGET_SCHEMA),
                    sql.Identifier(ref_table),
                    sql.SQL(", ").join(
                        sql.Identifier(c) for c in ref_columns
                    ),
                )
            else:
                continue

            target.execute(
                sql.SQL("ALTER TABLE {}.{} ADD CONSTRAINT {} {}").format(
                    sql.Identifier(TARGET_SCHEMA),
                    sql.Identifier(table),
                    sql.Identifier(name),
                    definition,
                )
            )


# ---------------------------------------------------------
# 6. ORDER TABLES BY FOREIGN KEY DEPENDENCIES
# ---------------------------------------------------------

def get_load_order(source):
    dependencies = {table: set() for table in TABLES}

    for table in TABLES:
        for (
            name,
            kind,
            columns,
            ref_schema,
            ref_table,
            ref_columns,
        ) in get_constraints(source, table):

            if (
                kind == "f"
                and ref_schema == SOURCE_SCHEMA
                and ref_table in TABLES
            ):
                dependencies[table].add(ref_table)

    order = []
    remaining = {
        table: set(refs)
        for table, refs in dependencies.items()
    }

    while remaining:
        ready = [
            table
            for table, refs in remaining.items()
            if not refs
        ]

        if not ready:
            raise RuntimeError(
                "Circular foreign-key dependency detected. "
                "Please review the selected tables before extraction."
            )

        for table in ready:
            order.append(table)
            del remaining[table]

        for refs in remaining.values():
            refs.difference_update(ready)

    return order


# ---------------------------------------------------------
# 7. COPY DATA
# ---------------------------------------------------------

def copy_table(source, target, table, columns, extracted_at):
    column_names = [c["name"] for c in columns]

    select_columns = sql.SQL(", ").join(
        sql.Identifier(c) for c in column_names
    )

    target_columns = sql.SQL(", ").join(
        [
            *(sql.Identifier(c) for c in column_names),
            sql.Identifier(METADATA_COLUMN),
        ]
    )

    select_query = sql.SQL(
        "SELECT {} FROM {}.{}"
    ).format(
        select_columns,
        sql.Identifier(SOURCE_SCHEMA),
        sql.Identifier(table),
    )

    copy_query = sql.SQL(
        "COPY {}.{} ({}) FROM STDIN"
    ).format(
        sql.Identifier(TARGET_SCHEMA),
        sql.Identifier(table),
        target_columns,
    )

    count = 0

    # Named cursor streams rows instead of loading the whole table in memory.
    with source.cursor(name=f"extract_{table}") as source_cur:
        source_cur.execute(select_query)

        with target.cursor() as target_cur:
            with target_cur.copy(copy_query) as copy:
                while True:
                    rows = source_cur.fetchmany(BATCH_SIZE)

                    if not rows:
                        break

                    for row in rows:
                        copy.write_row(tuple(row) + (extracted_at,))
                        count += 1

    return count


# ---------------------------------------------------------
# 8. MAIN EXTRACTION
# ---------------------------------------------------------

def main():
    source_config = get_config("SOURCE")
    target_config = get_config("TARGET")

    run_id = uuid.uuid4()
    started_at = datetime.now(timezone.utc)
    extracted_at = started_at

    print("=" * 55)
    print("CINESRIJEDA ANALYTICS EXTRACTOR")
    print("=" * 55)
    print(f"Run ID: {run_id}")
    print(f"Tables: {len(TABLES)}")
    print()

    with psycopg.connect(**source_config) as source:
        # One consistent snapshot; explicitly read-only.
        with source.transaction():
            source.execute(
                "SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY"
            )

            read_only = source.execute(
                "SHOW transaction_read_only"
            ).fetchone()[0]

            if read_only != "on":
                raise RuntimeError(
                    "Safety check failed: production connection is not read-only."
                )

            print("Production connection: read-only confirmed.")

            metadata = {
                table: get_columns(source, table)
                for table in TABLES
            }

            load_order = get_load_order(source)

            print("Load order:", " -> ".join(load_order))
            print()

            with psycopg.connect(**target_config) as target:
                create_log_table(target)
                start_log(target, run_id, started_at)

                results = {}

                try:
                    # One transaction for all destination DDL and data refresh.
                    with target.transaction():
                        create_tables(source, target, metadata)

                        truncate_list = sql.SQL(", ").join(
                            sql.SQL("{}.{}").format(
                                sql.Identifier(TARGET_SCHEMA),
                                sql.Identifier(table),
                            )
                            for table in TABLES
                        )

                        target.execute(
                            sql.SQL("TRUNCATE TABLE {}").format(
                                truncate_list
                            )
                        )

                        print("Starting full refresh...")
                        print()

                        for table in load_order:
                            count = copy_table(
                                source,
                                target,
                                table,
                                metadata[table],
                                extracted_at,
                            )

                            results[table] = count
                            print(f"{table}: {count:,} rows")

                        # Log success in the same transaction as the data.
                        finish_log(target, run_id, results)

                    print()
                    print("Extraction completed successfully.")

                except Exception as error:
                    try:
                        fail_log(target, run_id, error)
                    except Exception as log_error:
                        print(
                            f"WARNING: Could not record failure: {log_error}",
                            file=sys.stderr,
                        )

                    raise

    print()
    print(f"Run ID: {run_id}")
    print(f"Total rows: {sum(results.values()):,}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print()
        print(f"EXTRACTION FAILED: {error}", file=sys.stderr)
        print(
            "The destination data refresh was rolled back if it had started.",
            file=sys.stderr,
        )
        sys.exit(1)
