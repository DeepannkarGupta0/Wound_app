"""Convert all app ONNX models to float16 to shrink the APK.

All five bundled models now use float16 weights (I/O stays float32, so the
Kotlin engine needs no changes). Float16 accuracy checks matched float32 for
gate, attributes, tissue and wound mask. The two segmentation models are much
slower in float16 on CPU, which was accepted to get the APK near 120 MB.

Source float32 ONNX files are read from `contracts/models/` (gitignored) and
the float16 files are written into the Flutter app's bundled `assets/models/`.

Usage:
    .venv\\Scripts\\python.exe scripts\\make_fp16_app_models.py
"""
from __future__ import annotations

from pathlib import Path

import onnx
from onnxruntime.transformers.float16 import convert_float_to_float16

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "contracts" / "models"
DST = ROOT / "app_integration" / "WoundCare_TeamB_Handoff" / "assets" / "models"

# All bundled models use float16 to keep the APK near 120 MB.
FP16_MODELS = ["wound_type_gate_v1", "twa_attrs_v1", "twa_attrs_v1_b1", "wound_binseg_v1", "twa_tissue_seg_v1"]
FLOAT_MODELS: list[str] = []


def main() -> int:
    for name in FP16_MODELS:
        src = SRC / f"{name}.onnx"
        dst = DST / f"{name}.onnx"
        model = onnx.load(str(src))
        model16 = convert_float_to_float16(
            model,
            keep_io_types=True,
            disable_shape_infer=True,
            op_block_list=[
                "RandomNormal", "RandomNormalLike", "RandomUniformLike",
                "RandomUniform", "Multinomial",
            ],
        )
        onnx.save(model16, str(dst))
        print(f"{name}: {src.stat().st_size / 1048576:.2f} MB -> {dst.stat().st_size / 1048576:.2f} MB (float16)")
    for name in FLOAT_MODELS:
        src = SRC / f"{name}.onnx"
        dst = DST / f"{name}.onnx"
        import shutil
        shutil.copyfile(src, dst)
        print(f"{name}: kept float32 ({dst.stat().st_size / 1048576:.2f} MB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
