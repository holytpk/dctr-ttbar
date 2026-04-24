#!/usr/bin/env bash
# updated on 04/23/2026 - Lingqiang He

echo "=== DCTR setup on lxplus (EOS install) ==="

DCTR_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TOPCOFFEA_PARENT="$(cd "${DCTR_DIR}/.." && pwd -P)"
TOPCOFFEA_DIR="${TOPCOFFEA_PARENT}/topcoffea"

MAMBA_EXE="${HOME}/.local/bin/micromamba"
MAMBA_ROOT_PREFIX="/eos/home-l/lingqian/micromamba"
MAMBA_PKGS_DIRS="/eos/home-l/lingqian/micromamba/pkgs"

unset PYTHONPATH || true
unset PERL5LIB || true
unset PYTHONHOME || true
unset PYTHONUSERBASE || true
export PYTHONNOUSERSITE=1

mkdir -p "${MAMBA_ROOT_PREFIX}" "${MAMBA_PKGS_DIRS}"

cd "${DCTR_DIR}"

echo "=== Checking micromamba ==="
if [[ ! -x "${MAMBA_EXE}" ]]; then
  echo "[INFO] micromamba not found at ${MAMBA_EXE}"
  echo "[INFO] install it first, then rerun:"
  echo '  ${SHELL} <(curl -L micro.mamba.pm/install.sh)'
  exit 1
fi

export MAMBA_EXE
export MAMBA_ROOT_PREFIX
export MAMBA_PKGS_DIRS

eval "$("${MAMBA_EXE}" shell hook -s bash --root-prefix "${MAMBA_ROOT_PREFIX}")"

echo "=== micromamba info ==="
echo "MAMBA_EXE=${MAMBA_EXE}"
echo "MAMBA_ROOT_PREFIX=${MAMBA_ROOT_PREFIX}"
echo "MAMBA_PKGS_DIRS=${MAMBA_PKGS_DIRS}"

echo "=== Creating/updating dctr environment on EOS ==="
if micromamba env list | awk '{print $1}' | grep -qx dctr; then
  micromamba env update -n dctr -f environment.yml
else
  micromamba create -y -n dctr -f environment.yml
fi

echo "=== Activating dctr ==="
micromamba activate dctr

echo "=== Python/Pip after activation ==="
which python || true
which pip || true
python --version || true

if ! command -v python >/dev/null 2>&1; then
  echo "[ERROR] python is still not available after micromamba activate"
  exit 1
fi

echo "=== Upgrading pip inside env ==="
python -m pip install --upgrade pip setuptools wheel

echo "=== Installing dctr in editable mode (inside env, not ~/.local) ==="
python -m pip install -e .

echo "=== Cloning/installing topcoffea ==="
mkdir -p "${TOPCOFFEA_PARENT}"
cd "${TOPCOFFEA_PARENT}"

if [[ ! -d "${TOPCOFFEA_DIR}" ]]; then
  git clone https://github.com/TopEFT/topcoffea.git
else
  echo "[INFO] topcoffea already exists at ${TOPCOFFEA_DIR}"
fi

cd "${TOPCOFFEA_DIR}"
python -m pip install -e .

echo "=== Verifying imports ==="
python - <<'PY'
import importlib
mods = ["dctr", "topcoffea", "coffea", "torch", "awkward", "uproot"]
for m in mods:
    try:
        importlib.import_module(m)
        print("[OK] import", m)
    except Exception as e:
        print("[FAIL] import", m, "->", repr(e))
        raise
PY

echo
echo "=== Done ==="
echo "Activation for future shells:"
echo "  unset PYTHONPATH PERL5LIB PYTHONHOME PYTHONUSERBASE"
echo "  export PYTHONNOUSERSITE=1"
echo "  export MAMBA_EXE=${MAMBA_EXE}"
echo "  export MAMBA_ROOT_PREFIX=${MAMBA_ROOT_PREFIX}"
echo "  export MAMBA_PKGS_DIRS=${MAMBA_PKGS_DIRS}"
echo '  eval "$($MAMBA_EXE shell hook -s bash --root-prefix $MAMBA_ROOT_PREFIX)"'
echo "  micromamba activate dctr"
