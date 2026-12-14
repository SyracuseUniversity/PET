# PET (D71, 2; D72): sourced by the scripts in deploy/scripts. Loads one
# host's settings (deploy/hosts/<host>.env) and the secrets file, which
# lives outside the repo, and defines a few helpers. POSIX sh, so the same
# scripts run on this PC's WSL, the Pi and the Mac.

PET_DEPLOY=$(cd "$(dirname "$0")/.." && pwd)

pet_die() {
    echo "PET: $*" >&2
    exit 1
}

# The SHA-256 of a file (sha256sum here and on the Pi, shasum on a Mac).
pet_sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

# Check every file in a folder against its SHA256SUMS.
pet_sha256_check() {
    if command -v sha256sum >/dev/null 2>&1; then
        (cd "$1" && sha256sum -c --quiet SHA256SUMS)
    else
        (cd "$1" && shasum -a 256 -c --quiet SHA256SUMS)
    fi
}

# Load a host's settings. Refuses an empty or wildcard bind address, so
# nothing is ever published on every interface (deploy/README.txt).
pet_load() {
    host=${1:?a host name is needed: pc, pi or mac}
    envf=$PET_DEPLOY/hosts/$host.env
    [ -f "$envf" ] || pet_die "no settings file $envf"
    # A settings file that leaves PET_SECRETS_DIR empty gets the folder
    # already in use, else ~/pet-secrets: on this PC, deploy/ca's scripts
    # load pc, then the host they make certificates for, and must keep
    # the PC's folder (Corrections 3.31).
    secrets_in_use=${PET_SECRETS_DIR:-}
    # Only the settings choose these, never the caller's environment.
    unset PET_PUBLISH_ADDR PET_CHAIN
    set -a
    . "$envf"
    set +a
    : "${PET_SECRETS_DIR:=${secrets_in_use:-$HOME/pet-secrets}}"
    # D111: a numbered key set, made on this PC by deploy/ca/make_key_set.py
    # in a folder of its own; deploy/ca's scripts then read and write there
    # (its demo CA, the host's certificates, its packages), never in the
    # PC's own folder. Nothing on the Mac sets it.
    [ -z "${PET_KEY_SET_DIR:-}" ] || PET_SECRETS_DIR=$PET_KEY_SET_DIR
    # D88, b: a host whose address is not known when its settings are
    # written (the Mac) gets it from a small file carried with the secrets,
    # $PET_SECRETS_DIR/hosts/<host>.env, which may set only these three,
    # and the chain (D100: PET_CHAIN, hardhat or sepolia), so the USB
    # chooses it without a change to the kit.
    hostf=$PET_SECRETS_DIR/hosts/$host.env
    if [ -f "$hostf" ]; then
        l=$(grep -vE -e '^#' -e '^$' \
            -e '^PET_(BIND_ADDR|CERT_IPS|CERT_DNS)=[A-Za-z0-9.,:-]*$' \
            -e '^PET_CHAIN=(hardhat|sepolia)$' "$hostf" | head -n 1)
        [ -z "$l" ] || pet_die "$hostf may set only PET_BIND_ADDR, PET_CERT_IPS, PET_CERT_DNS and PET_CHAIN: $l"
        set -a
        . "$hostf"
        set +a
    fi
    # D99, D100: the chain, from the settings; Hardhat when none is named.
    : "${PET_CHAIN:=hardhat}"
    case $PET_CHAIN in
        hardhat | sepolia) ;;
        *) pet_die "PET_CHAIN is $PET_CHAIN in $envf: hardhat or sepolia" ;;
    esac
    export PET_CHAIN
    if [ -n "${PET_FOR_BUILD:-}" ]; then
        # A build publishes nothing (up.sh --build-only): a host whose
        # addresses are not set yet (the Mac's and the Pi's until the
        # router, D72, 6) can still build.
        : "${PET_BIND_ADDR:=127.0.0.1}" "${PET_CERT_IPS:=127.0.0.1}"
    fi
    case ${PET_BIND_ADDR:-} in
        "" | 0.0.0.0 | :: | "*")
            pet_die "PET_BIND_ADDR is empty or a wildcard in $envf (or in $hostf, D88, b)" ;;
    esac
    # Where the containers' ports are published, on the Docker host: the
    # bind address, except where Docker runs in a VM (the Mac: Colima's VM,
    # whose 127.0.0.1 Lima forwards to the bind address only; D87, 1).
    : "${PET_PUBLISH_ADDR:=$PET_BIND_ADDR}"
    case $PET_PUBLISH_ADDR in
        0.0.0.0 | :: | "*") pet_die "PET_PUBLISH_ADDR is a wildcard in $envf" ;;
    esac
    : "${PET_BUILD_DIR:=$HOME/pet-build}"
    PET_TAK_SERVER_CERT=${PET_CERT_IPS%%,*}
    [ -n "$PET_TAK_SERVER_CERT" ] || pet_die "PET_CERT_IPS is empty in $envf"
    PET_TAK_STAGE_DIR=$PET_BUILD_DIR/takfiles-$PET_TAK_VERSION
    # The images' tags name their architecture; the project name keeps
    # each group's containers and volumes apart (hosts/pc-arm64.env).
    PET_ARCH=${PET_PLATFORM#linux/}
    case $PET_ARCH in
        amd64 | arm64) ;;
        *) pet_die "unknown PET_PLATFORM $PET_PLATFORM in $envf" ;;
    esac
    : "${PET_COMPOSE_PROJECT:=pet-tak}"
    export PET_SECRETS_DIR PET_BUILD_DIR PET_TAK_SERVER_CERT PET_TAK_STAGE_DIR
    export PET_ARCH PET_COMPOSE_PROJECT PET_PUBLISH_ADDR
}

# Load the secrets file, first making any secret it lacks (letters and
# digits, never printed). Nobody types a secret into a file in the repo.
# The TAK group's two always; a caller names any others it needs, each as
# NAME, or NAME=prefix for a value that starts with prefix (S5: the phone
# keys' name:key form).
pet_secrets() {
    f=$PET_SECRETS_DIR/secrets.env
    mkdir -p "$PET_SECRETS_DIR"
    chmod 700 "$PET_SECRETS_DIR" 2>/dev/null || true
    if [ ! -f "$f" ]; then
        (umask 077 && : > "$f")
    fi
    for k in PET_TAK_DB_PASSWORD PET_TAK_DB_ADMIN_PASSWORD "$@"; do
        n=${k%%=*}
        if ! grep -q "^$n=." "$f"; then
            v=$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 32)
            case $k in *=*) v=${k#*=}$v ;; esac
            echo "$n=$v" >> "$f"
            echo "PET: made $n in $f"
        fi
    done
    set -a
    . "$f"
    set +a
}

pet_compose() {
    docker compose -p "$PET_COMPOSE_PROJECT" \
        -f "$PET_DEPLOY/tak/compose.yaml" "$@"
}
