#!/usr/bin/env bash

unset PYTHONPATH PERL5LIB PYTHONHOME PYTHONUSERBASE
export PYTHONNOUSERSITE=1

export MAMBA_EXE="$HOME/.local/bin/micromamba"
export MAMBA_ROOT_PREFIX="/eos/home-l/lingqian/micromamba"
export MAMBA_PKGS_DIRS="/eos/home-l/lingqian/micromamba/pkgs"

eval "$($MAMBA_EXE shell hook -s bash --root-prefix $MAMBA_ROOT_PREFIX)"
micromamba activate dctr

echo "=== DCTR env activated ==="
echo "python: $(which python)"
echo "pip   : $(which pip)"
python --version
