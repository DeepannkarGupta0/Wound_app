"""Generate free_gpu/TWA_FreeGPU_Training.ipynb (safe to re-run)."""
from __future__ import annotations

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent


def md(src: str):
    return {"cell_type": "markdown", "metadata": {}, "source": src.strip().splitlines(True)}


def code(src: str):
    return {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [], "source": src.strip().splitlines(True)}


cells = [
    md("""# Wound App — TWA training on free GPU (Kaggle / Colab)

**What this notebook does:** trains the Triangle of Wound Assessment (TWA) models on a free GPU
(Kaggle T4/P100 or Colab T4) using the repo's scripts, then exports ONNX models + metrics.

## Before you run (2 minutes)
1. Upload **`free_gpu/wound_twa_raw_data.zip`** (made by `scripts/make_free_gpu_bundle.py`)
   - **Kaggle (recommended — ~30 free GPU hours/week):** create a **private Dataset** named `wound-twa-data`
     and upload the zip there. Enable **Internet** + **GPU T4 x2 or P100** in Notebook settings.
   - **Colab:** upload the zip to Google Drive at `MyDrive/wound_twa_raw_data.zip`; choose **Runtime → GPU (T4)**.
2. Run cells top to bottom.
3. Download the results zip from `/kaggle/working/twa_trained_outputs.zip` (Kaggle Output tab) or from Colab files.

**Data included in the zip (core):** WoundAI refined (LUTSeg + WoundTissue), DFUTissueSegNet, WoundTiLS-MG public sample,
WoundcareVQA (json + extracted images), kaggle_footulcer (images + masks), kaggle_wound_classification.
Not included: old tier-model datasets, LowerLimb, SurgWound (add later if needed).
"""),
    md("## 1. Check GPU"),
    code("""!nvidia-smi
import torch
print("torch", torch.__version__, "| cuda:", torch.cuda.is_available(),
      "| gpu:", torch.cuda.get_device_name(0) if torch.cuda.is_available() else None)"""),
    md("## 2. Clone repo + install extra packages"),
    code("""import os, subprocess, pathlib
base = pathlib.Path('/kaggle/working') if pathlib.Path('/kaggle/working').exists() else pathlib.Path('/content')
REPO = base / 'Wound_app'
if not REPO.exists():
    subprocess.run(['git', 'clone', '-q', 'https://github.com/DeepannkarGupta0/Wound_app.git', str(REPO)], check=True)
os.chdir(REPO)
print('repo:', REPO)
print(subprocess.run(['git', 'log', '--oneline', '-1'], capture_output=True, text=True).stdout)
subprocess.run(['python', '-m', 'pip', 'install', '-q', '--upgrade', 'onnx', 'onnxruntime', 'onnxscript',
                'scikit-learn', 'pandas', 'pyyaml', 'matplotlib', 'pillow'], check=False)
# torch/torchvision are preinstalled on Kaggle/Colab (CUDA build)"""),
    md("## 3. Unzip the dataset bundle into the repo (`data/raw/...`)"),
    code("""import zipfile, pathlib, os, shutil, glob
os.chdir(REPO)
raw = REPO / 'data' / 'raw'
raw.mkdir(parents=True, exist_ok=True)
# 1) look for the zip anywhere in /kaggle/input (dataset slug can be anything) or Drive/Colab
cands = [pathlib.Path(p) for p in glob.glob('/kaggle/input/**/wound_twa_raw_data.zip', recursive=True)]
cands += [pathlib.Path('/content/drive/MyDrive/wound_twa_raw_data.zip'),
          pathlib.Path('/content/wound_twa_raw_data.zip'), REPO / 'free_gpu' / 'wound_twa_raw_data.zip']
z = next((p for p in cands if p.exists()), None)
if z is not None:
    print('unzipping', z)
    with zipfile.ZipFile(z) as zf:
        zf.extractall(REPO)
else:
    # 2) Kaggle may have auto-extracted the zip: look for data/raw folders inside /kaggle/input
    found = [pathlib.Path(p) for p in glob.glob('/kaggle/input/**/woundai_refined', recursive=True)]
    if found:
        src_raw = found[0].parent
        print('copying already-extracted data from', src_raw)
        for d in src_raw.iterdir():
            if not (raw / d.name).exists():
                shutil.copytree(d, raw / d.name)
    else:
        raise FileNotFoundError('Could not find wound_twa_raw_data.zip or extracted data in /kaggle/input. Print os.listdir("/kaggle/input") and check the dataset is attached.')
for d in ['woundai_refined', 'dfutissuesegnet', 'woundtils_mg_github', 'woundcarevqa', 'kaggle_footulcer', 'kaggle_wound_classification']:
    print(d, 'exists:', (raw / d).exists())"""),
    md("""## 4. Tissue segmentation (wound bed: epithelial / slough / granulation / necrotic)

Trains DeepLabV3 + MobileNetV3-Large on LUTSeg + DFUTissueSegNet + WoundTiLS-MG (249 train images), 30 epochs.
On Kaggle T4/P100 should take only a few minutes. Output: `runs/tissue_seg_freegpu_tissue_v3_*/best.pt` + `metrics.json`."""),
    code("""!python scripts/train_tissue_seg.py --epochs 30 --batch 8 --workers 4 --lr 2e-4 --size 256 --tag freegpu_tissue_v3"""),
    md("""## 5. TWA wound-bed attribute classifiers (WoundcareVQA, 6 tasks)

Bigger backbones that failed on the laptop (OOM) should work on free GPU. Run EfficientNet-B0 and MobileNetV3-Large."""),
    code("""!python scripts/train_twa_attributes.py --arch efficientnet_b0 --epochs 25 --batch 32 --workers 4 --lr 2e-4 --tag freegpu_effb0
!python scripts/train_twa_attributes.py --arch mobilenet_v3_large --epochs 25 --batch 32 --workers 4 --lr 2e-4 --tag freegpu_mbv3large"""),
    md("## 6. Optional: wound-type / healthy gate + binary wound segmentation (more epochs than laptop)"),
    code("""!python scripts/train_wound_type.py --epochs 8 --batch 48 --size 224 --workers 4 --lr 3e-4 --tag freegpu_woundtype
!python scripts/train_wound_seg_binary.py --epochs 10 --batch 12 --workers 4 --lr 1.5e-4 --tag freegpu_binseg"""),
    md("## 7. Export best models to ONNX + zip all results for download"),
    code("""import glob, subprocess
tissue = sorted(glob.glob('runs/tissue_seg_freegpu_tissue_v3_*/best.pt'))[-1]
attrs = sorted(glob.glob('runs/twa_attrs_freegpu_effb0_*/best.pt'))[-1]
print('tissue:', tissue); print('attrs:', attrs)
subprocess.run(['python', 'scripts/export_twa_onnx.py', '--tissue-ckpt', tissue, '--attrs-ckpt', attrs,
                '--out-dir', 'contracts/models'], check=True)
!zip -qr /kaggle/working/twa_trained_outputs.zip runs contracts/models 2>/dev/null || zip -qr twa_trained_outputs.zip runs contracts/models
print('DONE -> download twa_trained_outputs.zip (runs + contracts/models)')"""),
]

nb = {"cells": cells, "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
                                   "language_info": {"name": "python"}},
      "nbformat": 4, "nbformat_minor": 5}
(HERE / "TWA_FreeGPU_Training.ipynb").write_text(json.dumps(nb, indent=1), encoding="utf-8")
print("wrote", HERE / "TWA_FreeGPU_Training.ipynb")
