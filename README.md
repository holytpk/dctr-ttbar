# dctr-ttbar

This repository contains a DCTR-based workflow to learn reweighting between an EFT LO+jet sample and a central NLO POWHEG sample.

The current workflow has been tested on:
- EFT NanoGEN ROOT files
- SM POWHEG NanoAOD ROOT files

and supports:
- Coffea dataframe production
- smoke-test training with `analysis/train.py`
- plotting of NN outputs and ROC curves

# Setup

If conda or micromamba are not already available, choose one and install it.

Micromamba:
```bash
"${SHELL}" <(curl -L micro.mamba.pm/install.sh)
```

Then clone this repository:
```bash
git clone git@github.com:holytpk/dctr-ttbar.git
cd dctr-ttbar
```

Set up the micromamba environment:
```bash
unset PYTHONPATH
unset PERL5LIB
micromamba env create -f environment.yml
micromamba activate dctr
pip install -e .
```

This repository also depends on `topcoffea`, which is not yet available on PyPI, so clone and install it separately:

```bash
cd ..
git clone https://github.com/TopEFT/topcoffea.git
cd topcoffea
pip install -e .
cd ../dctr-ttbar
```

In later sessions, just activate the environment:
```bash
source activate_dctr.sh
```

If `activate_dctr.sh` is not present, equivalent manual activation is:
```bash
unset PYTHONPATH PERL5LIB PYTHONHOME PYTHONUSERBASE
export PYTHONNOUSERSITE=1
export MAMBA_EXE="$HOME/.local/bin/micromamba"
export MAMBA_ROOT_PREFIX="/eos/home-l/${USER}/micromamba"
export MAMBA_PKGS_DIRS="/eos/home-l/${USER}/micromamba/pkgs"
eval "$($MAMBA_EXE shell hook -s bash --root-prefix $MAMBA_ROOT_PREFIX)"
micromamba activate dctr
```

# Environment notes

The environment currently requires:
- Python 3.10
- PyTorch 2.3.1
- Coffea 0.7.22
- scikit-learn
- topcoffea

If needed, update the environment with:
```bash
micromamba env update -n dctr -f environment.yml
```

# Input compatibility

The following have been tested successfully:
- EFT NanoGEN ROOT files with:
  - `Events`
  - `genWeight`
  - `GenPart`
  - `GenJet`
  - `GenJet_partonFlavour`
- POWHEG SM NanoAOD ROOT files with the same required branches

A small 5-file check script is provided:
```bash
./check_dctr_inputs_small.sh
```

This script:
- checks VOMS proxy
- tests a small subset of EFT and POWHEG files
- verifies NanoAOD/Coffea compatibility
- writes small JSON filelists for smoke tests

# Main scripts

- `analysis/data_processor.py`
  - creates pandas dataframes containing the variables used for neural network training
  - applies top mass cuts removing events with top mass < 150 GeV or > 195 GeV

- `analysis/run_NN_processor.py`
  - run script for `analysis/data_processor.py` and other Coffea processors
  - can run with `futures` for small local tests, or `work_queue` for full runs

Typical local smoke test:
```bash
cd analysis
python run_NN_processor.py \
  ../eft_nanogen_5files.json \
  -x futures \
  -t \
  -p data_processor.py \
  -o eft_nanogen_5files_df
```

and similarly for POWHEG:
```bash
python run_NN_processor.py \
  ../powheg_nanoaod_5files.json \
  -x futures \
  -t \
  -p data_processor.py \
  -o powheg_nanoaod_5files_df
```

- `analysis/df_accumulator.py`
  - accumulator class for pandas dataframes
  - used by `analysis/data_processor.py`

Note: output `.pkl.gz` files contain a `DataframeAccumulator`, not a bare pandas DataFrame.
Use `.get()` or `._df` to access the actual dataframe.

- `analysis/make_pytorch_datasets.py`
  - converts dataframe inputs into NumPy datasets for PyTorch-based workflows

- `analysis/config.yaml`
  - config file template for `train.py`
  - needs to contain these entries at minimum: `inputs`, `standardization`, `model`, `params`, `monitoring`

- `analysis/train.py`
  - trains a neural network directly from dataframe `.pkl.gz` files specified in `config.yaml`
  - can be run locally for a quick test using command line options (`--config`, `--outdir`, `--cores`)
  - can be submitted as a condor job using `condor_submissions/run_train.py`

Example smoke-test training:
```bash
python train.py \
  --config smoke_test/smoke_train_config.yaml \
  --outdir "$(pwd)/smoke_test" \
  --cores 1
```

Outputs include:
- `training_outputs/final_model.pt`
- training and validation CSV logs
- plots of loss, ROC, and NN outputs

- `condor_submissions/run_train.py`
  - wrapper for submitting training jobs to Condor

# Current caveats

1. `DataframeAccumulator` vs pandas DataFrame  
Several scripts assume direct DataFrame input but actually receive `DataframeAccumulator` objects from Coffea output.
The current workflow patches this by using `.get()` when loading `.pkl.gz` files.

2. `make_pytorch_datasets.py` and `train.py` are not fully aligned  
`make_pytorch_datasets.py` currently writes `.npy` arrays, while `train.py` expects dataframe `.pkl.gz` files.
For now, the tested smoke-test training path is to use `train.py` directly on dataframe outputs from `run_NN_processor.py`.

3. EFT weights  
The current smoke test demonstrates the technical pipeline, not the final EFT-physics workflow.
For full EFT use, point-specific EFT event weights still need to be propagated into the dataframe `weights` column before large-scale training.

# Recommended development workflow

1. Run `check_dctr_inputs_small.sh`
2. Produce small EFT / POWHEG dataframe outputs with `run_NN_processor.py`
3. Run a smoke-test training with `train.py`
4. Scale up to chunked Condor production
5. Add point-specific EFT weighting for physics use

# Work queue / Condor notes

For large-scale production, chunk the inputs:
- EFT: about 20-50 ROOT files per job
- POWHEG: about 5-20 ROOT files per job

This is especially important for remote XRootD POWHEG inputs.
