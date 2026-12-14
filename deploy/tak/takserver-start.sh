#!/bin/bash
# PET (D74-D76): the takserver image's entry point.
#   server  TAK Server's config, messaging and API services (the set TAK's
#           guide gives for a Raspberry Pi; PET uses neither TAK's plugin
#           manager nor its retention service)
#   schema  TAK's schema tool, once: creates or upgrades the cot database's
#           tables as martiuser, then exits (the tak-schema container)
# Both first write /opt/tak/CoreConfig.xml from TAK's CoreConfig.example.xml:
# the database at tak-db, its password from the secret, PET's pool size,
# this host's server certificate, and the user file in state/ (a volume).
set -euo pipefail
cd /opt/tak
mode=${1:-server}

pw=$(cat /run/secrets/tak_db_password)
case $pw in "" | *[!A-Za-z0-9]*)
    echo "the database password must be letters and digits only" >&2; exit 1 ;;
esac
cert=${PET_TAK_SERVER_CERT:?PET_TAK_SERVER_CERT is not set}
case $cert in "" | *[!A-Za-z0-9.-]*)
    echo "bad server certificate name: $cert" >&2; exit 1 ;;
esac
conns=${PET_TAK_DB_CONNECTIONS:-32}
case $conns in "" | *[!0-9]*)
    echo "bad PET_TAK_DB_CONNECTIONS: $conns" >&2; exit 1 ;;
esac

umask 077
sed -e 's#jdbc:postgresql://127.0.0.1:5432/cot#jdbc:postgresql://tak-db:5432/cot#g' \
    -e "s#username=\"martiuser\" password=\"\"#username=\"martiuser\" password=\"$pw\"#" \
    -e "s#numDbConnections=\"200\"#numDbConnections=\"$conns\"#" \
    -e "s#certs/files/takserver.jks#certs/files/$cert.jks#g" \
    -e 's#<File location="UserAuthenticationFile.xml"/>#<File location="state/UserAuthenticationFile.xml"/>#' \
    CoreConfig.example.xml > CoreConfig.xml
for want in 'jdbc:postgresql://tak-db:5432/cot' "numDbConnections=\"$conns\"" \
            "certs/files/$cert.jks" 'state/UserAuthenticationFile.xml'; do
    grep -qF "$want" CoreConfig.xml || { echo "CoreConfig.xml lacks $want" >&2; exit 1; }
done
grep -qF 'password=""' CoreConfig.xml && { echo "CoreConfig.xml has no password" >&2; exit 1; }
umask 022

case $mode in
schema)
    echo "PET: TAK's schema tool, against tak-db as martiuser"
    exec java -jar db-utils/SchemaManager.jar upgrade
    ;;
server)
    for f in "certs/files/$cert.jks" certs/files/truststore-root.jks; do
        if [ ! -s "$f" ]; then
            echo "no $f: make the certificates first (deploy/scripts/up.sh does)" >&2
            exit 1
        fi
    done
    # Each TAK service, if TAKIgniteConfig.xml is missing, checks and then
    # copies TAKIgniteConfig.example.xml to it, so two starting together
    # can both copy and one fail (Corrections 3.16). Copy it once here,
    # as TAK would, before any of them starts.
    if [ ! -e TAKIgniteConfig.xml ]; then
        cp TAKIgniteConfig.example.xml TAKIgniteConfig.xml
        echo "PET: TAKIgniteConfig.xml made from TAK's example"
    fi
    # TAK's setenv.sh reads variables that may be unset (its heap sizes).
    set +u
    . ./setenv.sh
    set -u
    pids=()
    java -jar -Xmx${CONFIG_MAX_HEAP}m -Dspring.profiles.active=config takserver.war &
    pids+=($!)
    java -jar -Xmx${MESSAGING_MAX_HEAP}m -Dspring.profiles.active=messaging takserver.war &
    pids+=($!)
    java -jar -Xmx${API_MAX_HEAP}m -Dspring.profiles.active=api -Dkeystore.pkcs12.legacy takserver.war &
    pids+=($!)
    stopping=0
    trap 'stopping=1; kill "${pids[@]}" 2>/dev/null || true' TERM INT
    rc=0
    wait -n "${pids[@]}" || rc=$?
    kill "${pids[@]}" 2>/dev/null || true
    wait || true
    if [ "$stopping" = 1 ]; then
        echo "PET: TAK Server stopped"
        exit 0
    fi
    echo "PET: a TAK service ended (status $rc); the others were stopped" >&2
    exit 1
    ;;
*)
    echo "usage: takserver-start.sh server|schema" >&2
    exit 2
    ;;
esac
