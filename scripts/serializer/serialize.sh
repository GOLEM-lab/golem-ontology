
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# GOLEM RDF Serializer
# ============================================================
#
# Generates RDF/XML (.owl) and JSON-LD (.jsonld) serializations
# from a canonical Turtle (.ttl) ontology.
#
# Generated files are stored alongside the input Turtle file.
# Dependencies are installed in a temporary virtual environment
# outside the repository.
#
# ============================================================

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

RDFLIB_VERSION="7.1.4"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONVERTER="$SCRIPT_DIR/convert.py"

# ------------------------------------------------------------
# Input validation
# ------------------------------------------------------------

if [[ $# -ne 1 ]]; then
    echo "Usage:"
    echo "  ./scripts/serializer/serialize.sh <ontology.ttl>"
    exit 1
fi

TTL_INPUT="$1"

if [[ "$TTL_INPUT" != *.ttl ]]; then
    echo "[ERROR] Input file must have a .ttl extension: $TTL_INPUT"
    exit 1
fi

# Resolve relative paths against the current working directory.
if [[ "$TTL_INPUT" = /* ]]; then
    TTL_FILE="$TTL_INPUT"
else
    TTL_FILE="$PWD/$TTL_INPUT"
fi

if [[ ! -f "$TTL_FILE" ]]; then
    echo "[ERROR] Input file not found: $TTL_FILE"
    exit 1
fi

if [[ ! -f "$CONVERTER" ]]; then
    echo "[ERROR] Converter script not found: $CONVERTER"
    exit 1
fi

# ------------------------------------------------------------
# Requirements
# ------------------------------------------------------------

if ! command -v python3 >/dev/null 2>&1; then
    echo "[ERROR] Python 3 is required but was not found."
    exit 1
fi

# ------------------------------------------------------------
# Temporary environment
# ------------------------------------------------------------

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/golem-serializer.XXXXXX")"

cleanup() {
    rm -rf "$WORK_DIR"
}

trap cleanup EXIT

VENV_DIR="$WORK_DIR/.venv"
PYTHON="$VENV_DIR/bin/python"

# ------------------------------------------------------------
# Build and execution
# ------------------------------------------------------------

echo "======================================"
echo "GOLEM Serialization Build"
echo "======================================"
echo
echo "Source:       $TTL_FILE"
echo "RDFLib:       $RDFLIB_VERSION"
echo "Workspace:    $WORK_DIR"
echo

echo "[1/3] Creating temporary Python environment..."

python3 -m venv "$VENV_DIR"

echo "[2/3] Installing RDFLib $RDFLIB_VERSION..."

PIP_DISABLE_PIP_VERSION_CHECK=1 \
PIP_NO_INPUT=1 \
"$PYTHON" -m pip install \
    --quiet \
    "rdflib==$RDFLIB_VERSION"

echo "[3/3] Generating and validating serializations..."

"$PYTHON" "$CONVERTER" "$TTL_FILE"

echo
echo "======================================"
echo "Serialization completed successfully"
echo "======================================"
