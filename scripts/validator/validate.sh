
#!/usr/bin/env bash

# ============================================================
# GOLEM Ontology Validator
# ============================================================
#
# Validates a GOLEM ontology locally or in a CI/CD workflow.
#
# Validation stages:
#
#   --syntax       Validate Turtle syntax.
#   --profile      Validate OWL 2 DL profile compliance.
#   --coherence    Check logical consistency and class
#                  satisfiability using HermiT.
#   --full         Run all validation stages.
#
# Configuration:
#
#   --robot PATH   Use a specific ROBOT JAR.
#   --memory SIZE  Java maximum heap size (default: 8G).
#   --help         Display this help message.
#
# ROBOT dependency:
#
#   Version: 1.9.11
#
#   If ROBOT_JAR is not supplied, the script downloads ROBOT
#   automatically and caches it outside the repository:
#
#   ~/.cache/golem-validator/robot/robot-1.9.11.jar
#
#   XDG_CACHE_HOME is respected when configured.
#
# Usage:
#
#   ./scripts/validator/validate.sh --full ontology.ttl
#
#   ./scripts/validator/validate.sh --syntax ontology.ttl
#
#   ./scripts/validator/validate.sh --profile ontology.ttl
#
#   ./scripts/validator/validate.sh --coherence ontology.ttl
#
#   ./scripts/validator/validate.sh --profile --coherence ontology.ttl
#
#   ./scripts/validator/validate.sh --full --memory 8G ontology.ttl
#
#   ./scripts/validator/validate.sh --full --robot /path/to/robot.jar ontology.ttl
#
# Environment variables:
#
#   ROBOT_JAR       Optional path to an existing ROBOT JAR.
#   ROBOT_MEMORY    Java maximum heap size (default: 8G).
#   XDG_CACHE_HOME  Optional cache directory.
#
# ============================================================

set -Eeuo pipefail

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

ROBOT_VERSION="1.9.11"

ROBOT_DOWNLOAD_URL="https://github.com/ontodev/robot/releases/download/v${ROBOT_VERSION}/robot.jar"

CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}"
ROBOT_CACHE_DIR="$CACHE_ROOT/golem-validator/robot"
CACHED_ROBOT_JAR="$ROBOT_CACHE_DIR/robot-${ROBOT_VERSION}.jar"

MEMORY="${ROBOT_MEMORY:-8G}"
ROBOT_JAR="${ROBOT_JAR:-}"

RUN_SYNTAX=false
RUN_PROFILE=false
RUN_COHERENCE=false

SOURCE=""

# ------------------------------------------------------------
# Output helpers
# ------------------------------------------------------------

info() {
    printf '\n[INFO] %s\n' "$*"
}

success() {
    printf '[PASS] %s\n' "$*"
}


error() {
    printf '\n[ERROR] %s\n' "$*" >&2
}

usage() {
    cat <<'EOF'

========================
GOLEM Ontology Validator
========================

Usage:
  validate.sh [OPTIONS] ONTOLOGY.ttl

Validation options:
  --syntax       Validate Turtle syntax.
  --profile      Validate OWL 2 DL profile compliance.
  --coherence    Check logical consistency and class satisfiability.
  --full         Run all validation stages.

Configuration options:
  --robot PATH   Use a specific ROBOT JAR.
  --memory SIZE  Java maximum heap size (default: 8G).
  --help         Display this help message.

Environment variables:
  ROBOT_JAR       Optional path to an existing ROBOT JAR.
  ROBOT_MEMORY    Java maximum heap size (default: 8G).
  XDG_CACHE_HOME  Optional cache directory.

ROBOT dependency:
  Version 1.9.11 is downloaded automatically if necessary.

Examples:
  ./scripts/validator/validate.sh --full ontology.ttl

  ./scripts/validator/validate.sh --syntax ontology.ttl

  ./scripts/validator/validate.sh --profile --coherence ontology.ttl

  ./scripts/validator/validate.sh --full --memory 8G ontology.ttl

  ./scripts/validator/validate.sh --full --robot /path/to/robot.jar ontology.ttl
EOF
}

# ------------------------------------------------------------
# Argument parsing
# ------------------------------------------------------------

while [[ $# -gt 0 ]]; do

    case "$1" in

        --syntax)
            RUN_SYNTAX=true
            shift
            ;;

        --profile)
            RUN_PROFILE=true
            shift
            ;;

        --coherence)
            RUN_COHERENCE=true
            shift
            ;;

        --full)
            RUN_SYNTAX=true
            RUN_PROFILE=true
            RUN_COHERENCE=true
            shift
            ;;

        --robot)
            if [[ $# -lt 2 || -z "$2" ]]; then
                error "Missing argument for --robot."
                usage
                exit 2
            fi

            ROBOT_JAR="$2"
            shift 2
            ;;

        --memory)
            if [[ $# -lt 2 || -z "$2" ]]; then
                error "Missing argument for --memory."
                usage
                exit 2
            fi

            MEMORY="$2"
            shift 2
            ;;

        --help|-h)
            usage
            exit 0
            ;;

        --*)
            error "Unknown option: $1"
            usage
            exit 2
            ;;

        *)
            if [[ -n "$SOURCE" ]]; then
                error "Only one ontology file may be provided."
                usage
                exit 2
            fi

            SOURCE="$1"
            shift
            ;;

    esac

done

# ------------------------------------------------------------
# Validate arguments
# ------------------------------------------------------------

if [[ -z "$SOURCE" ]]; then
    error "No ontology file provided."
    usage
    exit 2
fi

if [[ "$RUN_SYNTAX" == false &&
      "$RUN_PROFILE" == false &&
      "$RUN_COHERENCE" == false ]]; then

    error "No validation stage selected. Use --full or select individual checks."
    usage
    exit 2
fi

if [[ ! -f "$SOURCE" ]]; then
    error "Ontology file not found: $SOURCE"
    exit 1
fi

if [[ "${SOURCE##*.}" != "ttl" ]]; then
    error "The input ontology must be a Turtle (.ttl) file."
    exit 1
fi

# Resolve the ontology path.
SOURCE_DIR="$(cd -- "$(dirname -- "$SOURCE")" && pwd)"
SOURCE="$SOURCE_DIR/$(basename -- "$SOURCE")"

# Validate Java memory configuration.
if [[ ! "$MEMORY" =~ ^[1-9][0-9]*[kKmMgG]?$ ]]; then
    error "Invalid Java memory value: $MEMORY"
    error "Examples of valid values: 4G, 8G, 512M."
    exit 2
fi

# ------------------------------------------------------------
# Check Java
# ------------------------------------------------------------

if ! command -v java >/dev/null 2>&1; then
    error "Java was not found. Please install Java and ensure it is available in PATH."
    exit 1
fi

# ------------------------------------------------------------
# Java compatibility options
# ------------------------------------------------------------

JAVA_OPTIONS=()

# Suppress terminally deprecated sun.misc.Unsafe warnings
# on JDK versions that support this option.
#
# Older Java versions do not recognise this option, so test
# its availability before adding it to the JVM arguments.

if java --sun-misc-unsafe-memory-access=allow -version \
    >/dev/null 2>&1; then

    JAVA_OPTIONS+=(--sun-misc-unsafe-memory-access=allow)

fi

# ------------------------------------------------------------
# Resolve ROBOT dependency
# ------------------------------------------------------------

if [[ -n "$ROBOT_JAR" ]]; then

    # An explicit path or ROBOT_JAR environment variable
    # takes precedence over the automatic download.

    if [[ ! -f "$ROBOT_JAR" ]]; then
        error "Configured ROBOT JAR not found: $ROBOT_JAR"
        exit 1
    fi

    ROBOT_DIR="$(cd -- "$(dirname -- "$ROBOT_JAR")" && pwd)"
    ROBOT_JAR="$ROBOT_DIR/$(basename -- "$ROBOT_JAR")"

    info "Using configured ROBOT JAR:"
    printf '  %s\n' "$ROBOT_JAR"

else

    # Use the cached version if already available.

    if [[ -s "$CACHED_ROBOT_JAR" ]]; then

        ROBOT_JAR="$CACHED_ROBOT_JAR"

        info "Using cached ROBOT ${ROBOT_VERSION}:"
        printf '  %s\n' "$ROBOT_JAR"

    else

        info "ROBOT ${ROBOT_VERSION} is not cached."
        info "Downloading ROBOT from the official GitHub release."

        mkdir -p "$ROBOT_CACHE_DIR"

        DOWNLOAD_TMP="$ROBOT_CACHE_DIR/.robot-${ROBOT_VERSION}.download.$$"

        cleanup_download() {
            rm -f -- "$DOWNLOAD_TMP"
        }

        trap cleanup_download EXIT

        if command -v curl >/dev/null 2>&1; then

            if ! curl \
                --fail \
                --location \
                --silent \
                --show-error \
                --retry 3 \
                --output "$DOWNLOAD_TMP" \
                "$ROBOT_DOWNLOAD_URL"; then

                error "Failed to download ROBOT."
                exit 1
            fi

        elif command -v wget >/dev/null 2>&1; then

            if ! wget \
                --quiet \
                --tries=3 \
                --output-document="$DOWNLOAD_TMP" \
                "$ROBOT_DOWNLOAD_URL"; then

                error "Failed to download ROBOT."
                exit 1
            fi

        else

            error "Neither curl nor wget is available."
            error "Install one of them to download ROBOT automatically."
            exit 1

        fi

        if [[ ! -s "$DOWNLOAD_TMP" ]]; then
            error "The downloaded ROBOT JAR is empty."
            exit 1
        fi

        # Move the completed download into the cache.
        mv -- "$DOWNLOAD_TMP" "$CACHED_ROBOT_JAR"

        ROBOT_JAR="$CACHED_ROBOT_JAR"

        trap - EXIT

        success "ROBOT ${ROBOT_VERSION} downloaded and cached."

    fi

fi

# ------------------------------------------------------------
# Temporary workspace
# ------------------------------------------------------------

TEMP_BASE="${TMPDIR:-/tmp}"

if [[ ! -d "$TEMP_BASE" || ! -w "$TEMP_BASE" ]]; then
    TEMP_BASE="/tmp"
fi

WORK_DIR="$(mktemp -d "${TEMP_BASE%/}/golem-validator.XXXXXX")"

cleanup() {
    rm -rf -- "$WORK_DIR"
}

trap cleanup EXIT

SYNTAX_OUTPUT="$WORK_DIR/syntax_check.ttl"
CLOSURE="$WORK_DIR/ontology_closure.owl"
PROFILE_REPORT="$WORK_DIR/profile_report.tsv"

# ------------------------------------------------------------
# Header
# ------------------------------------------------------------

info "GOLEM Ontology Validator"

printf '  Ontology: %s\n' "$SOURCE"
printf '  ROBOT:    %s\n' "$ROBOT_JAR"
printf '  Version:  %s (automatic cache version)\n' "$ROBOT_VERSION"
printf '  Memory:   %s\n' "$MEMORY"
printf '  Workspace: %s\n' "$WORK_DIR"

# ------------------------------------------------------------
# Stage 1: Turtle syntax
# ------------------------------------------------------------

if [[ "$RUN_SYNTAX" == true ]]; then

    info "Stage 1: Turtle syntax validation"

    if ! java "${JAVA_OPTIONS[@]}" "-Xmx${MEMORY}" \
        -jar "$ROBOT_JAR" convert \
        --input "$SOURCE" \
        --output "$SYNTAX_OUTPUT"; then

        error "Turtle syntax validation failed."
        exit 1
    fi

    if [[ ! -s "$SYNTAX_OUTPUT" ]]; then
        error "Turtle syntax validation produced an empty output file."
        exit 1
    fi

    success "Turtle syntax is valid."

fi

# ------------------------------------------------------------
# Prepare ontology import closure
# ------------------------------------------------------------

if [[ "$RUN_PROFILE" == true || "$RUN_COHERENCE" == true ]]; then

    info "Preparing ontology and import closure"

    if ! java "${JAVA_OPTIONS[@]}" "-Xmx${MEMORY}" \
        -jar "$ROBOT_JAR" merge \
        --input "$SOURCE" \
        --collapse-import-closure true \
        --output "$CLOSURE"; then

        error "Failed to merge ontology and import closure."
        exit 1
    fi

    if [[ ! -s "$CLOSURE" ]]; then
        error "The merged ontology closure is empty."
        exit 1
    fi

    success "Ontology and import closure prepared."

fi

# ------------------------------------------------------------
# Stage 2: OWL 2 DL profile
# ------------------------------------------------------------

if [[ "$RUN_PROFILE" == true ]]; then

    info "Stage 2: OWL 2 DL profile validation"

    if ! java "${JAVA_OPTIONS[@]}" "-Xmx${MEMORY}" \
        -jar "$ROBOT_JAR" validate-profile \
        --input "$CLOSURE" \
        --profile DL \
        --output "$PROFILE_REPORT"; then

        error "OWL 2 DL profile validation failed."
        exit 1
    fi

    if [[ ! -s "$PROFILE_REPORT" ]]; then
        error "OWL 2 DL profile report was not generated."
        exit 1
    fi

    if ! grep -Fq "Ontology and imports closure in profile" "$PROFILE_REPORT"; then

        error "The ontology and its import closure do not pass the OWL 2 DL profile check."

        printf '\nProfile report:\n'
        cat "$PROFILE_REPORT"

        exit 1
    fi

    success "Ontology and import closure conform to OWL 2 DL."

fi

# ------------------------------------------------------------
# Stage 3: Logical coherence
# ------------------------------------------------------------

if [[ "$RUN_COHERENCE" == true ]]; then

    info "Stage 3: Logical coherence validation (HermiT)"

    if ! java "${JAVA_OPTIONS[@]}" "-Xmx${MEMORY}" \
        -jar "$ROBOT_JAR" reason \
        --input "$CLOSURE" \
        --reasoner hermit; then

        error "Logical coherence validation failed."
        error "The ontology may be inconsistent or contain unsatisfiable classes."

        exit 1
    fi

    success "Logical coherence validation passed."
    success "No logical inconsistency or unsatisfiable classes detected."

fi

# ------------------------------------------------------------
# Final report
# ------------------------------------------------------------

info "Validation completed successfully."

printf '\n'
printf '%s\n' "============================================================"
printf '%s\n' "VALIDATION SUMMARY"
printf '%s\n' "============================================================"

if [[ "$RUN_SYNTAX" == true ]]; then
    success "Turtle syntax"
fi

if [[ "$RUN_PROFILE" == true ]]; then
    success "OWL 2 DL profile"
fi

if [[ "$RUN_COHERENCE" == true ]]; then
    success "Logical coherence (consistency and class satisfiability)"
fi

printf '%s\n' "============================================================"
printf '\n'
