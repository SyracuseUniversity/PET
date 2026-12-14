#!/bin/bash
# PET (D75): the TAK database's first start. The postgres image runs this
# once, as postgres, when its data folder is empty, against a temporary
# server that listens on its socket only. It makes martiuser (TAK's
# database owner) and the cot database, runs TAK's setup.sql as superuser
# (the PostGIS and pgcrypto extensions, which martiuser cannot create), and
# replaces the access list so that only martiuser can log in over the
# network, only from the containers' own network, with a password. TAK's
# schema tool runs afterwards in the tak-schema container (compose.yaml).
set -euo pipefail

psql -v ON_ERROR_STOP=1 --username postgres --dbname postgres <<'SQL'
\set pw `cat /run/secrets/tak_db_password`
CREATE ROLE martiuser LOGIN PASSWORD :'pw' INHERIT CREATEDB NOCREATEROLE;
CREATE DATABASE cot OWNER martiuser;
SQL

psql -v ON_ERROR_STOP=1 --username postgres --dbname cot \
    -f /opt/tak/db-utils/setup.sql

cat > "$PGDATA/pg_hba.conf" <<'EOF'
# PET (tak-db-init.sh): the socket inside this container, and martiuser
# over the containers' network only, with a password.
local   all     all                     trust
host    cot     martiuser   samenet     scram-sha-256
EOF
echo "PET: martiuser, the cot database and its extensions made; access list set"
