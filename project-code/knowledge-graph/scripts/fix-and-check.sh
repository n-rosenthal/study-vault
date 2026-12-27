#!/usr/bin/env bash

# Corrige problemas conhecidos e verifica o projeto.
# Pode ser executado de qualquer diretório.

set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT"

echo "========================================"
echo " Knowledge Graph - Fix and Check"
echo "========================================"

# ------------------------------------------------------------
# 1. Corrigir documentação incompatível com Clippy.
# ------------------------------------------------------------

echo
echo "[1/4] Verificando documentação em src/org.rs..."

python3 - <<'PY'
from pathlib import Path
import sys

path = Path("src/org.rs")
source = path.read_text(encoding="utf-8")

old = """/// Interpreta títulos de seção Org-mode.
///
/// Exemplos:
///
/// * Seção
/// ** Subseção
/// *** Subsubseção
fn parse_heading"""

new = """/// Interpreta títulos de seção Org-mode.
///
/// Exemplos:
///
/// ```text
/// * Seção
/// ** Subseção
/// *** Subsubseção
/// ```
fn parse_heading"""

if old in source:
    source = source.replace(old, new, 1)
    path.write_text(source, encoding="utf-8")
    print("Documentação corrigida.")

elif new in source:
    print("Documentação já está corrigida.")

else:
    print(
        "ERRO: bloco de documentação não encontrado. "
        "Nenhuma alteração realizada."
    )
    sys.exit(1)
PY

# ------------------------------------------------------------
# 2. Formatação.
# ------------------------------------------------------------

echo
echo "[2/4] Formatando projeto..."

cargo fmt

# ------------------------------------------------------------
# 3. Compilação e testes.
# ------------------------------------------------------------

echo
echo "[3/4] Verificando compilação..."

cargo check

echo
echo "Executando testes..."

cargo test

# ------------------------------------------------------------
# 4. Clippy.
# ------------------------------------------------------------

echo
echo "[4/4] Executando Clippy..."

cargo clippy --all-targets -- -D warnings

# ------------------------------------------------------------
# Resultado.
# ------------------------------------------------------------

echo
echo "========================================"
echo " Todas as verificações foram concluídas!"
echo "========================================"
