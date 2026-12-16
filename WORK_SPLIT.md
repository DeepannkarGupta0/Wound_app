# WORK_SPLIT.md — who does what (for the kickoff meet)

Focus of this doc: **your team = Team B (Optimization & App)**. Team A stays on
data collection + model training. The single thing that links them is the
**frozen handoff** (weights + calibration images + preprocessing module v1.0).

Open `WORK_SPLIT.svg` in a browser to present the diagram (or print it).

---

## Diagram (Mermaid — renders on GitHub / VS Code / Notion)

```mermaid
flowchart TD
    subgraph A["TEAM A — Data & Model Training (2 members)"]
        A1["1 · Collect<br/>real photos + public datasets<br/>(DFUC, Kaggle)"]
        A2["2 · Label<br/>doctors verify: 4-tier + boxes"]
        A3["3 · Train<br/>Stage-1 detector +<br/>teacher → distill Stage-2"]
        A4["4 · Package<br/>ONNX weights + ~100 calibration imgs<br/>+ preprocessing module v1.0"]
        A1 --> A2 --> A3 --> A4
    end

    H["HANDOFF (file drop, freeze Week 1):<br/>ONNX weights + calibration images + preprocessing v1.0"]
    A4 --> H

    subgraph B["TEAM B — Optimization & App  ★ YOUR TEAM"]
        direction TB
        subgraph B1["Member 1 — Edge / Model Optimization"]
            B1a["INT8 quantization<br/>ONNX → TFLite / ORT Mobile"]
            B1b["Verify accuracy<br/>Tier-3 recall must not drop"]
            B1c["Benchmark RAM + latency<br/>on a real low-end phone"]
            B1a --> B1b --> B1c
        end
        subgraph B2["Member 2 — Android App & Pipeline"]
            B2a["Camera UI + framing/blur check<br/>+ offline voice"]
            B2b["2-stage pipeline<br/>detect → 15% crop → preprocess → classify"]
            B2c["3-question safety rules +<br/>Hindi/Chhattisgarhi UI + SQLite history"]
            B2a --> B2b --> B2c
        end
    end

    H --> B1a
    H --> B2b

    M["INTEGRATION (Week 3): full pipeline offline on a low-end Android phone"]
    B1c --> M
    B2c --> M

    M -. "real photos + accuracy feedback" .-> A1
```

---

## Team B — the two members (your team)

Both run **in parallel**; they must agree on one thing daily: the **file/format
contract** between Group 1 and Group 2.

### Member 1 — Edge / Model Optimization
Owns "same accuracy, tiny and fast."

1. **INT8 quantization** — take Team A's ONNX models, quantize to TFLite (LiteRT)
   or ONNX Runtime Mobile using the calibration images. Use QAT if plain
   post-training quantization hurts accuracy.
2. **Accuracy guardrail** — re-run eval after quantizing. **Tier-3 (urgent)
   recall must not drop**; if it does, re-tune and reject the export.
3. **Benchmark on device** — measure peak RAM + latency on the actual low-end
   phone class (~₹10k Android). Pick the final runtime (ORT Mobile vs LiteRT,
   NMS in-app).
4. **Deliver** — final quantized model files + a one-page benchmark/accuracy
   report to Member 2.

### Member 2 — Android App & Pipeline
Owns "the thing the user actually holds."

1. **Camera flow** — framing guide, blur/darkness check before inference, big
   buttons, **offline voice** prompts (Hindi first, Chhattisgarhi next).
2. **2-stage pipeline on-device** — run detector → 15% padded crop → shared
   preprocessing (same module as training) → classifier. Sequential memory use.
3. **Result + safety logic** — 3 yes/no symptom questions; any urgent answer
   forces "go to hospital" regardless of image. Show tier + plain-language next
   action, never a diagnosis.
4. **History** — local SQLite: timestamped photos + tier so users see healing
   trend over days.
5. **Deliver** — working offline APK + RAM/latency numbers from the real device.

### The rule that keeps them unblocked
- **Member 1 works with dummy pretrained models on Day 1** and swaps in Team A's
  real weights when the handoff lands.
- **Member 2 builds the app shell + pipeline with dummy models on Day 1** too.
- Neither waits on Team A.

---

## The only cross-team contract (freeze Week 1)

| Thing | Value (agree + write down) |
|---|---|
| Stage-1 output | padded 224×224 RGB crop + confidence |
| Preprocessing | one frozen module + **version hash** (CLAHE/color constancy) |
| Stage-2 input | 224×224 RGB tensor, fixed dtype/layout |
| Calibration set | ~100 images, **stratified by skin tone + class** |
| Fallback | detection conf < 0.35 → ask retake / center crop |

---

## Talking points for the meet
1. Your team (B) = **INT8 optimization + offline Android app**, split by Member 1
   (models/runtime) and Member 2 (app/pipeline).
2. Team A = **data + training**; they hand over ONNX + calibration + preprocessing.
3. Fix the **handoff contract in Week 1** so nobody waits.
4. **Tier-3 recall is the non-negotiable metric** — never trade it for size/speed
   without the doctors signing off.
5. Anything that needs a clinical call (label mapping, "is ischemia urgent") →
   **route to the doctors**, not the ML team.
6. Action this week: Member 1 sets up quant pipeline with dummy models; Member 2
   gets the camera + dummy pipeline running offline on a real phone.
