#!/usr/bin/env bash
# Funções e variáveis comuns. Quem chama define PROJECT_ID (obrigatório).
set -euo pipefail

: "${PROJECT_ID:?Defina PROJECT_ID, ex.: export PROJECT_ID=meu-projeto}"
export REGION="${REGION:-southamerica-east1}"
export ZONE="${ZONE:-southamerica-east1-c}"
export CLUSTER="${CLUSTER:-f2m-gke}"
export STATE_BUCKET="${STATE_BUCKET:-${PROJECT_ID}-f2m-tfstate}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT

need() { command -v "$1" >/dev/null || { echo "Falta o comando: $1" >&2; exit 1; }; }
