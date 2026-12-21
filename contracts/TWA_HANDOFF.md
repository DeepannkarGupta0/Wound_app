# contracts/TWA_HANDOFF.md — TWA models handoff (22 Dec 2026)

New direction: **Triangle of Wound Assessment (TWA)** medical outputs → 4 simple patient labels
(see `contracts/TWA_TO_4_LABELS_DRAFT.md`, pending doctor sign-off).
Old T0–T3 tier model is archived in `archive/tier_model_v1/` (tag `tier-model-v1-archive`).

## Models exported (fp32 ONNX + sidecar JSON) in `contracts/models/`

| File | Size | Purpose | Input | Output |
|---|---|---|---|---|
| `twa_tissue_seg_v1.onnx` + `.json` | 42.0 MB (ONNX 44.1 MB file) | Tissue segmentation of wound bed (DeepLabV3-MobileNetV3-Large, 256px, fine-tuned v2) | `input` float32 NCHW `[batch,3,256,256]`, RGB, `(uint8/255 - mean)/std`, mean `[0.485,0.456,0.406]`, std `[0.229,0.224,0.225]`; bilinear resize raw RGB photo to 256×256 (**no CLAHE**) | `logits` float32 `[batch,5,256,256]`; softmax over dim=1; classes `0 background, 1 epithelial, 2 slough, 3 granulation, 4 necrotic`; compute % from foreground classes 1–4 |
| `twa_tissue_seg_v1_384.onnx` + `.json` | 42.0 MB (ONNX 44.1 MB file) | Optional second tissue model (384px) for 2-model ensemble | same normalization; bilinear resize raw RGB to **384×384** | `logits` `[batch,5,384,384]`; ensemble = average softmax probs (resized to same grid) |
| `twa_attrs_v1.onnx` + `.json` | 5.9 MB | Wound-bed attribute classifier (MobileNetV3-Small multi-head, 6 tasks) | `input` float32 NCHW `[batch,3,224,224]`, RGB, `/255` + same ImageNet mean/std; raw image bilinear resize to 224×224 | `logits` float32 `[batch, sum_classes=33]`, concatenated slices in order `wound_type(7), wound_thickness(6), tissue_color(6), drainage_amount(6), drainage_type(5), infection(3)`; softmax per slice; vocabularies in sidecar JSON |

- PyTorch ↔ ONNXRuntime parity checked: tissue 256px max abs diff **5.48e-06**, tissue 384px **1.19e-05**, attrs **2.15e-06**.
- **Flip TTA fix (22 Dec):** un-flip model output before averaging. With correct flip TTA:
  - `twa_tissue_seg_v1` (v2 256): LUTSeg val mDice **0.500**, dominant-tissue acc **63.3%**; DFU test mDice 0.519, dom 81.2%; combined val/test dom 70.0%
  - `twa_tissue_seg_v1_384`: LUTSeg val mDice 0.500, dom 53.3%; DFU test mDice 0.543, dom 81.2%
  - **2-model ensemble (256+384) with TTA:** LUTSeg val mDice **0.509** (epithelial 0.367, slough 0.373, granulation 0.717, necrotic 0.580); DFU test mDice 0.544; combined dom 66.7%
  - **3-model ensemble (v1+v2+384) with TTA:** LUTSeg val mDice 0.508, DFU test 0.548, combined dominant acc **71.7%** (best overall; needs v1 checkpoint too, ~132 MB models)
  - Single model with TTA ~4× slower per image → on-device latency must be benchmarked; optional.
- Uncompressed total this pair ≈ **50 MB fp32** — **fits the agreed app download budget of 100–200 MB (team decision 22 Dec 2026)**.
  INT8 quantization is optional (speed/RAM/battery gain, expect ~12–14 MB) and no longer required for size.
- Old `preprocess-v1` golden vectors / calibration set belong to the **archived tier model** — not used by these TWA models.

## Checkpoints (in `runs/`, gitignored)
- Tissue v1 (best DFU test): `runs/tissue_seg_combined_20261221-233052/best.pt`
- Tissue v2 fine-tuned (better LUTSeg val / epithelial+slough; exported): `runs/tissue_seg_combined_ft_20261221-235812/best.pt`
- TWA attrs (best accuracy, exported): `runs/twa_attrs_mobilenet_v3_small_20261221-233340/best.pt`
- TWA attrs (class-balanced, better macro-F1 0.251 vs 0.222 but lower test accuracy 0.556 vs 0.613):
  `runs/twa_attrs_balanced_20261222-000141/best.pt`

## Metrics summary (small-data research baseline, NOT clinical)
**Tissue segmentation**
- v1: DFUTissueSegNet test (n=16) dominant-tissue accuracy **81.3%**, mean foreground Dice 0.540; LUTSeg val (n=30) mDice 0.452, dominant acc 46.7%
- v2 (fine-tuned with Dice loss + rotation + boosted epithelial/slough/necrotic weights): LUTSeg val mDice **0.477**, dominant acc **56.7%**, epithelial Dice 0.344, slough 0.386, granulation 0.663, necrotic 0.516; DFUTissueSegNet test dominant 68.8% (trade-off; n=16)
**Wound-bed attributes (WoundcareVQA test n=152)**
- Exported model: test mean accuracy **0.613** (val best 0.642): wound_type 0.829, infection 0.750, drainage_type 0.618, drainage_amount 0.539, tissue_color 0.513, thickness 0.428; mean macro-F1 ≈ 0.22
- Class-balanced variant: test mean accuracy 0.556; mean macro-F1 ≈ 0.251 (infection 0.39, thickness 0.32, drainage_type 0.31)

## What is NOT predicted yet
Wound edge (maceration, dehydration, undermining, rolled), periwound skin (maceration, excoriation, dry skin,
hyperkeratosis, callus, eczema), wound size/location, progress labels; no infection-spreading severity
beyond the 3-way WoundcareVQA infection label. These remain app checklist / doctor TWA test inputs.
No doctor TWA test photos yet — they arrive after model update; evaluate against them when received.

## Additional experiments tried (22 Dec)
- Tissue @384px + flip TTA fine-tune: LUTSeg val mDice 0.374 (worse), DFU test dominant 87.5% (n=16, mDice 0.477) → not exported.
- Attrs EfficientNet-B0: hit CUDA OOM on this machine (pagefile/VRAM limit); MobileNetV3-Large ran partially (best ckpt saved): test acc 0.569, macro-F1 0.267.
- Ensemble (original small + balanced + MBv3-Large softmax average): test acc 0.602, macro-F1 0.255 (best macro-F1; original single stays best accuracy 0.613).
- End-to-end demo script: `scripts/predict_twa.py --image <photo>` (tissue ONNX + attrs ONNX → medical findings + DRAFT 4-label + reasons + open doctor questions). Tested on a WoundcareVQA test image.

## Reproduce
```powershell
.venv\\Scripts\\python.exe scripts\\train_tissue_seg.py --epochs 18 --batch 4 --workers 0 --tag combined
.venv\\Scripts\\python.exe scripts\\train_tissue_seg.py --resume runs\\tissue_seg_combined_*/best.pt --epochs 18 --batch 4 --workers 0 --lr 1.5e-4 --tag combined_ft
.venv\\Scripts\\python.exe scripts\\train_twa_attributes.py --epochs 20 --batch 16 --workers 0
.venv\\Scripts\\python.exe scripts\\export_twa_onnx.py --tissue-ckpt runs\\tissue_seg_combined_ft_*/best.pt --attrs-ckpt runs\\twa_attrs_mobilenet_v3_small_*/best.pt
```
