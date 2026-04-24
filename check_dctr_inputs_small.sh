#!/usr/bin/env bash

source "$(dirname "$0")/activate_dctr.sh"

echo "=== checking VOMS proxy ==="
if ! command -v voms-proxy-info >/dev/null 2>&1; then
  echo "[ERROR] voms-proxy-info not found"
  echo "Run: source /cvmfs/cms.cern.ch/cmsset_default.sh"
  exit 1
fi

if ! voms-proxy-info -exists -valid 6:00 >/dev/null 2>&1; then
  echo "[INFO] No valid proxy found, running voms-proxy-init..."
  voms-proxy-init -voms cms -valid 192:00 || exit 1
fi

if ! command -v dasgoclient >/dev/null 2>&1; then
  echo "[ERROR] dasgoclient not found"
  echo "Run: source /cvmfs/cms.cern.ch/cmsset_default.sh"
  exit 1
fi

EFT_DIR="/eos/user/l/lingqian/EFT_FullRun2/nanogen_TT01j2lCARef_minimal_cut_EFT_turned_on_test"
POWHEG_DATASET="/TTTo2L2Nu_TuneCP5_13TeV-powheg-pythia8/RunIIAutumn18NanoAOD-102X_upgrade2018_realistic_v15-v1/NANOAODSIM"

echo "=== making 5-file lists ==="
find "${EFT_DIR}" -maxdepth 1 -type f -name '*.root' | sort | grep -v '_457.root$' | head -5 > eft_5files.txt
dasgoclient -query="file dataset=${POWHEG_DATASET}" | sort | head -5 > powheg_5files.txt

cat > check_dctr_inputs_small.py <<'PY'
import json
import awkward as ak
import uproot
from coffea.nanoevents import NanoEventsFactory, NanoAODSchema

NanoAODSchema.warn_missing_crossrefs = False

POWHEG_REDIRECTOR = "root://cms-xrd-global.cern.ch//"

def read_list(path):
    with open(path) as f:
        return [x.strip() for x in f if x.strip()]

def check_one(path, label):
    out = {
        "label": label,
        "file": path,
        "uproot_open": False,
        "has_Events": False,
        "has_Runs": False,
        "has_genWeight": False,
        "has_GenPart": False,
        "has_GenJet": False,
        "has_GenJet_partonFlavour": False,
        "nanoevents_ok": False,
        "n_events": None,
        "events_with_2tops": None,
        "error": ""
    }

    try:
        with uproot.open(path, timeout=60) as f:
            out["uproot_open"] = True
            out["has_Events"] = "Events" in f
            out["has_Runs"] = "Runs" in f
            if not out["has_Events"]:
                out["error"] = "Missing Events tree"
                return out

            evt = f["Events"]
            keys = set(evt.keys())
            out["n_events"] = evt.num_entries
            out["has_genWeight"] = "genWeight" in keys
            out["has_GenPart"] = any(k.startswith("GenPart_") for k in keys)
            out["has_GenJet"] = any(k.startswith("GenJet_") for k in keys)
            out["has_GenJet_partonFlavour"] = "GenJet_partonFlavour" in keys

        events = NanoEventsFactory.from_root(
            path,
            treepath="Events",
            schemaclass=NanoAODSchema,
            entry_stop=2000,
        ).events()

        genpart = events.GenPart
        is_final = genpart.hasFlags(["fromHardProcess", "isLastCopy"])
        tops = genpart[is_final & (abs(genpart.pdgId) == 6)]

        out["nanoevents_ok"] = True
        out["events_with_2tops"] = int(ak.sum(ak.num(tops) >= 2))

    except Exception as e:
        out["error"] = repr(e)

    return out

def show(r):
    ok = (
        r["uproot_open"] and
        r["has_Events"] and
        r["has_genWeight"] and
        r["has_GenPart"] and
        r["has_GenJet"] and
        r["nanoevents_ok"]
    )
    tag = "OK" if ok else "FAIL"
    print("=" * 120)
    print(f"[{tag}] {r['label']}")
    for k in [
        "file", "uproot_open", "has_Events", "has_Runs", "has_genWeight",
        "has_GenPart", "has_GenJet", "has_GenJet_partonFlavour",
        "nanoevents_ok", "n_events", "events_with_2tops", "error"
    ]:
        print(f"{k:26s}: {r[k]}")

eft_files = read_list("eft_5files.txt")
powheg_files = [POWHEG_REDIRECTOR + x for x in read_list("powheg_5files.txt")]

results = {"eft": [], "powheg": []}

print("\n### EFT 5-file check ###")
for f in eft_files:
    r = check_one(f, "EFT")
    show(r)
    results["eft"].append(r)

print("\n### POWHEG 5-file check ###")
for f in powheg_files:
    r = check_one(f, "POWHEG")
    show(r)
    results["powheg"].append(r)

with open("check_dctr_inputs_small.json", "w") as f:
    json.dump(results, f, indent=2)

print("\nWrote check_dctr_inputs_small.json")
PY

python check_dctr_inputs_small.py | tee check_dctr_inputs_small.log

echo "=== writing 5-file JSONs ==="
python - <<'PY'
import json

with open("check_dctr_inputs_small.json") as f:
    rep = json.load(f)

eft_files = [
    r["file"] for r in rep["eft"]
    if r["uproot_open"] and r["has_Events"] and r["has_genWeight"] and r["has_GenPart"] and r["has_GenJet"] and r["nanoevents_ok"]
]

powheg_files = [
    r["file"] for r in rep["powheg"]
    if r["uproot_open"] and r["has_Events"] and r["has_genWeight"] and r["has_GenPart"] and r["has_GenJet"] and r["nanoevents_ok"]
]

with open("eft_nanogen_5files.json", "w") as f:
    json.dump({"files": eft_files, "WCnames": ["ctGRe", "ctGIm"]}, f, indent=2)

with open("powheg_nanoaod_5files.json", "w") as f:
    json.dump({"files": powheg_files, "WCnames": []}, f, indent=2)

print("wrote eft_nanogen_5files.json with", len(eft_files), "good EFT files")
print("wrote powheg_nanoaod_5files.json with", len(powheg_files), "good POWHEG files")
PY
