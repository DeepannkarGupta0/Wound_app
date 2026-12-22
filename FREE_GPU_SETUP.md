# FREE_GPU_SETUP.md — train on Kaggle / Colab free GPU

Local laptop limited us (15 GB RAM, 8 GB pagefile, 8 GB VRAM → worker crashes, EfficientNet-B0 CUDA OOM).
Free cloud GPUs fix this: Kaggle gives ~30 GPU hours/week (T4 x2 or P100, 16 GB VRAM, ~30 GB RAM);
Colab gives free T4 sessions.

## 0. Data bundle
`scripts/make_free_gpu_bundle.py` created **`free_gpu/wound_twa_raw_data.zip`** (gitignored — upload manually).
It contains `data/raw/` core datasets needed by the training scripts:
- `woundai_refined` (LUTSeg 141 + WoundTissue 13)
- `dfutissuesegnet` (DFUTissueSegNet labeled + 600 unlabeled DFU images)
- `woundtils_mg_github` (WoundTiLS-MG public sample 101 pairs)
- `woundcarevqa` (json + 748 extracted images)
- `kaggle_footulcer` (810 train + 200 val images/masks + 200 test images)
- `kaggle_wound_classification` (2,940 images, 10 classes)
Not included in core zip: old tier Kaggle data, LowerLimb, SurgWound, rupeshsah/wound (add if needed).

## Option A — Kaggle Notebooks (recommended)
1. Go to kaggle.com → **Datasets → New Dataset** → upload `free_gpu/wound_twa_raw_data.zip` (private dataset, name `wound-twa-data`).
2. **Code → New Notebook** → Settings: **Accelerator = GPU T4 x2 or P100**, **Internet = On**.
3. Upload `free_gpu/TWA_FreeGPU_Training.ipynb` (File → Import Notebook) or create a notebook and paste the cells.
   The notebook:
   - checks GPU,
   - clones this repo (`https://github.com/DeepannkarGupta0/Wound_app.git`),
   - unzips `/kaggle/input/wound-twa-data/wound_twa_raw_data.zip` into the repo,
   - trains tissue segmentation (30 epochs), TWA attributes with **EfficientNet-B0** + **MobileNetV3-Large** (bigger models that OOM'd on the laptop),
   - optionally retrains wound-type gate & binary wound segmentation with more epochs/batch,
   - exports ONNX models and zips `runs + contracts/models` to `/kaggle/working/twa_trained_outputs.zip` (download from Output tab).
4. Run all cells (takes roughly 15–40 min depending on epochs/model).
5. Download `twa_trained_outputs.zip`, unzip into the local repo (`runs/` and `contracts/models/` are gitignored for weights — keep them local / commit sidecars).

## Option B — Google Colab
1. Upload `free_gpu/wound_twa_raw_data.zip` to Google Drive at `MyDrive/wound_twa_raw_data.zip`.
2. Open `free_gpu/TWA_FreeGPU_Training.ipynb` in Colab (File → Upload notebook), Runtime → Change runtime type → **T4 GPU**.
3. Run all cells (the notebook auto-detects `/content/drive/MyDrive/wound_twa_raw_data.zip`).
4. Download `twa_trained_outputs.zip` from the Files panel / Drive.

## Manual commands (if not using notebook)
```bash
git clone https://github.com/DeepannkarGupta0/Wound_app.git
cd Wound_app
unzip /path/to/wound_twa_raw_data.zip -d .
python scripts/train_tissue_seg.py --epochs 30 --batch 8 --workers 4 --lr 2e-4 --size 256 --tag freegpu_tissue_v3
python scripts/train_twa_attributes.py --arch efficientnet_b0 --epochs 25 --batch 32 --workers 4 --lr 2e-4 --tag freegpu_effb0
python scripts/train_twa_attributes.py --arch mobilenet_v3_large --epochs 25 --batch 32 --workers 4 --lr 2e-4 --tag freegpu_mbv3large
python scripts/export_twa_onnx.py --tissue-ckpt runs/tissue_seg_freegpu_tissue_v3_*/best.pt \
  --attrs-ckpt runs/twa_attrs_freegpu_effb0_*/best.pt --out-dir contracts/models
```

## Notes
- Kaggle/Colab have PyTorch CUDA preinstalled; only `onnx/onnxruntime/onnxscript/scikit-learn/pandas/pyyaml` installed by notebook.
- The exported ONNX files are small enough for the app budget (tissue ~42 MB, attrs ~6 MB each, gate ~6 MB, wound seg ~42 MB).
- Do not upload doctor/patient private photos to public Kaggle datasets — keep doctor TWA test photos local only.
- If the full WoundTiLS-MG (788 images, request access) arrives, add it under `data/raw/woundtils_mg_full/` and extend `load_samples()` in `scripts/train_tissue_seg.py` (same 0–4 tissue mapping as the sample).
