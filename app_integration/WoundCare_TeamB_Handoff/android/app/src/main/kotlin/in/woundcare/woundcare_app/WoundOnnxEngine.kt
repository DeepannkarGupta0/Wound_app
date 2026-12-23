package `in`.woundcare.woundcare_app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import io.flutter.FlutterInjector
import java.io.ByteArrayInputStream
import java.nio.FloatBuffer
import java.util.Collections
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min

/**
 * On-device TWA ONNX pipeline (offline, CPU):
 *  1. wound_type_gate_v1  -> wound type / normal / out-of-scope gate (224x224, MobileNetV3-Large)
 *  2. wound_binseg_v1     -> binary wound mask + area % (256x256)
 *  3. twa_attrs_v1 (+ twa_attrs_v1_b1) -> TWA wound-bed attributes (224x224, two models averaged)
 *  4. twa_tissue_seg_v1   -> tissue percentages over wound mask (384x384)
 *
 * One ONNX session is loaded at a time to keep peak memory low.
 * Returns raw per-photo probabilities to Dart; clinical rules live in Dart.
 */
class WoundOnnxEngine(private val context: Context) {
    private val env: OrtEnvironment by lazy { OrtEnvironment.getEnvironment() }

    companion object {
        const val MODEL_VERSION = "twa-onnx-v1.2+groupedgate20261223+2label"

        private val MEAN = floatArrayOf(0.485f, 0.456f, 0.406f)
        private val STD = floatArrayOf(0.229f, 0.224f, 0.225f)

        private const val GATE_SIZE = 224
        private const val BINSEG_SIZE = 256
        private const val ATTRS_SIZE = 224
        private const val TISSUE_SIZE = 384

        private val GATE_CLASSES = listOf(
            "Abrasions", "Bruises", "Burns", "Cut", "Diabetic Wounds",
            "Laseration", "Normal", "Pressure Wounds", "Surgical Wounds", "Venous Wounds",
        )
        private val ULCER_CLASSES = setOf("Diabetic Wounds", "Pressure Wounds", "Venous Wounds")

        private val ATTR_ORDER = listOf(
            "wound_type", "wound_thickness", "tissue_color",
            "drainage_amount", "drainage_type", "infection",
        )
        private val ATTR_SPLITS = intArrayOf(7, 6, 6, 6, 5, 3)
        private val ATTR_VOCABS = mapOf(
            "wound_type" to listOf("arterial", "atypical", "pressure", "surgical", "traumatic", "unknown", "venous"),
            "wound_thickness" to listOf("not_applicable", "stage_I", "stage_II", "stage_III", "stage_IV", "unstageable"),
            "tissue_color" to listOf("hard_dry_black", "other", "pink_white", "red_granular", "red_moist", "yellow_brown_grey"),
            "drainage_amount" to listOf("copious", "minimal", "moderate", "no_exudate", "not_applicable", "scant"),
            "drainage_type" to listOf("not_applicable", "purulent", "sanguineous", "serosanguinous", "serous"),
            "infection" to listOf("infected", "not_infected", "unclear"),
        )
        private val TISSUE_CLASSES = listOf("background", "epithelial", "slough", "granulation", "necrotic")
    }

    fun analyze(jpegImages: List<ByteArray>, tta: Boolean): Map<String, Any> {
        require(jpegImages.isNotEmpty()) { "No images supplied" }
        val bitmaps = jpegImages.map { decodeBaseBitmap(it) }
        try {
            val gateResults = runStage("wound_type_gate_v1.onnx") { session ->
                bitmaps.map { runGate(session, it) }
            }
            val binsegAndMasks = runStage("wound_binseg_v1.onnx") { session ->
                bitmaps.map { runBinseg(session, it) }
            }
            val attrsA = runStage("twa_attrs_v1.onnx") { session ->
                bitmaps.map { runAttrsLogits(session, it) }
            }
            val attrsB = runStage("twa_attrs_v1_b1.onnx") { session ->
                bitmaps.map { runAttrsLogits(session, it) }
            }
            val attrsResults = bitmaps.indices.map { combineAttrs(attrsA[it], attrsB[it]) }
            val tissueResults = runStage("twa_tissue_seg_v1.onnx") { session ->
                bitmaps.mapIndexed { i, bmp ->
                    runTissue(session, bmp, binsegAndMasks[i].second, tta)
                }
            }

            val photos = mutableListOf<Map<String, Any>>()
            for (i in bitmaps.indices) {
                photos.add(
                    mapOf(
                        "gate" to gateResults[i],
                        "binseg" to binsegAndMasks[i].first,
                        "attrs" to attrsResults[i],
                        "tissue" to tissueResults[i],
                    )
                )
            }
            return mapOf(
                "model_version" to MODEL_VERSION,
                "photos" to photos,
            )
        } finally {
            for (bmp in bitmaps) {
                if (!bmp.isRecycled) bmp.recycle()
            }
        }
    }

    private fun assetKey(path: String): String =
        FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(path)

    private fun <T> runStage(modelFile: String, block: (OrtSession) -> T): T {
        val bytes = context.assets.open(assetKey("assets/models/$modelFile")).use { it.readBytes() }
        val opts = OrtSession.SessionOptions()
        opts.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
        opts.setIntraOpNumThreads(min(4, Runtime.getRuntime().availableProcessors()))
        opts.setInterOpNumThreads(1)
        val session = try {
            env.createSession(bytes, opts)
        } finally {
            opts.close()
        }
        return try {
            block(session)
        } finally {
            session.close()
        }
    }

    private fun decodeBaseBitmap(jpeg: ByteArray): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            throw IllegalArgumentException("Could not decode photo")
        }
        // Decode at a modest size: model inputs are 192..384 px, so ~768 px is plenty
        // and keeps phone memory low.
        var sample = 1
        val maxDim = max(bounds.outWidth, bounds.outHeight)
        while (maxDim / (sample * 2) >= 512) sample *= 2
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bmp = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, decodeOpts)
            ?: throw IllegalArgumentException("Could not decode photo")

        val orientation = try {
            ExifInterface(ByteArrayInputStream(jpeg)).getAttributeInt(
                ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL,
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.setRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.setRotate(270f)
                matrix.postScale(-1f, 1f)
            }
        }
        if (!matrix.isIdentity) {
            val transformed = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, matrix, true)
            if (transformed !== bmp) bmp.recycle()
            bmp = transformed
        }
        return bmp
    }

    /** RGB -> NCHW float tensor: resize to size x size, /255, ImageNet normalise. */
    private fun preprocess(bitmap: Bitmap, size: Int): FloatArray {
        val scaled = Bitmap.createScaledBitmap(bitmap, size, size, true)
        val pixels = IntArray(size * size)
        scaled.getPixels(pixels, 0, size, 0, 0, size, size)
        if (scaled !== bitmap) scaled.recycle()
        val plane = size * size
        val out = FloatArray(3 * plane)
        for (i in pixels.indices) {
            val p = pixels[i]
            val r = ((p shr 16) and 0xFF) / 255f
            val g = ((p shr 8) and 0xFF) / 255f
            val b = (p and 0xFF) / 255f
            out[i] = (r - MEAN[0]) / STD[0]
            out[plane + i] = (g - MEAN[1]) / STD[1]
            out[2 * plane + i] = (b - MEAN[2]) / STD[2]
        }
        return out
    }

    private fun flipInput(input: FloatArray, size: Int, flipH: Boolean, flipW: Boolean): FloatArray {
        val plane = size * size
        val out = FloatArray(input.size)
        for (c in 0 until 3) {
            val base = c * plane
            for (y in 0 until size) {
                val sy = if (flipH) size - 1 - y else y
                for (x in 0 until size) {
                    val sx = if (flipW) size - 1 - x else x
                    out[base + y * size + x] = input[base + sy * size + sx]
                }
            }
        }
        return out
    }

    private fun softmax(values: FloatArray): FloatArray {
        var m = values[0]
        for (v in values) if (v > m) m = v
        var sum = 0.0
        val out = FloatArray(values.size)
        for (i in values.indices) {
            val e = exp((values[i] - m).toDouble())
            out[i] = e.toFloat()
            sum += e
        }
        for (i in out.indices) out[i] = (out[i] / sum).toFloat()
        return out
    }

    private fun runFlatLogits(session: OrtSession, input: FloatArray, size: Int): FloatArray {
        val shape = longArrayOf(1, 3, size.toLong(), size.toLong())
        val tensor = OnnxTensor.createTensor(env, FloatBuffer.wrap(input), shape)
        try {
            val results = session.run(Collections.singletonMap("input", tensor))
            try {
                @Suppress("UNCHECKED_CAST")
                val out = results.get(0).value as Array<FloatArray>
                return out[0].copyOf()
            } finally {
                results.close()
            }
        } finally {
            tensor.close()
        }
    }

    private fun runGate(session: OrtSession, bitmap: Bitmap): Map<String, Any> {
        val input = preprocess(bitmap, GATE_SIZE)
        val probs = softmax(runFlatLogits(session, input, GATE_SIZE))
        var best = 0
        for (i in probs.indices) if (probs[i] > probs[best]) best = i
        val label = GATE_CLASSES[best]
        val scope = when (label) {
            "Normal" -> "normal"
            in ULCER_CLASSES -> "in_scope_ulcer"
            else -> "out_of_scope"
        }
        return mapOf(
            "label" to label,
            "confidence" to probs[best].toDouble(),
            "scope" to scope,
            "probabilities" to probs.map { it.toDouble() },
        )
    }

    private fun runBinseg(session: OrtSession, bitmap: Bitmap): Pair<Map<String, Any>, BooleanArray> {
        val input = preprocess(bitmap, BINSEG_SIZE)
        val shape = longArrayOf(1, 3, BINSEG_SIZE.toLong(), BINSEG_SIZE.toLong())
        val tensor = OnnxTensor.createTensor(env, FloatBuffer.wrap(input), shape)
        val mask = BooleanArray(BINSEG_SIZE * BINSEG_SIZE)
        var countPixels = 0
        var probSum = 0.0
        var minX = BINSEG_SIZE
        var minY = BINSEG_SIZE
        var maxX = -1
        var maxY = -1
        try {
            val results = session.run(Collections.singletonMap("input", tensor))
            try {
                @Suppress("UNCHECKED_CAST")
                val out = results.get(0).value as Array<Array<Array<FloatArray>>>
                val c0 = out[0][0]
                val c1 = out[0][1]
                for (y in 0 until BINSEG_SIZE) {
                    for (x in 0 until BINSEG_SIZE) {
                        val a = c0[y][x]
                        val b = c1[y][x]
                        val m = max(a, b)
                        val e0 = exp((a - m).toDouble())
                        val e1 = exp((b - m).toDouble())
                        val p1 = (e1 / (e0 + e1)).toFloat()
                        probSum += p1
                        if (p1 >= 0.5f) {
                            mask[y * BINSEG_SIZE + x] = true
                            countPixels++
                            if (x < minX) minX = x
                            if (x > maxX) maxX = x
                            if (y < minY) minY = y
                            if (y > maxY) maxY = y
                        }
                    }
                }
            } finally {
                results.close()
            }
        } finally {
            tensor.close()
        }
        val areaPct = countPixels * 100.0 / mask.size.toDouble()
        val bbox: List<Double>? = if (countPixels > 0) listOf(
            minX.toDouble() / BINSEG_SIZE,
            minY.toDouble() / BINSEG_SIZE,
            maxX.toDouble() / BINSEG_SIZE,
            maxY.toDouble() / BINSEG_SIZE,
        ) else null
        val result = mapOf(
            "wound_detected" to (areaPct >= 1.0),
            "wound_area_percent" to areaPct,
            "mean_wound_prob" to (probSum / mask.size.toDouble()),
            "bbox_norm_xyxy" to (bbox ?: emptyList<Double>()),
        )
        return Pair(result, mask)
    }

    private fun runAttrsLogits(session: OrtSession, bitmap: Bitmap): FloatArray {
        val input = preprocess(bitmap, ATTRS_SIZE)
        return runFlatLogits(session, input, ATTRS_SIZE)
    }

    /** Averages the softmax probabilities of the two TWA attribute models. */
    private fun combineAttrs(logitsA: FloatArray, logitsB: FloatArray): Map<String, Any> {
        val attrs = mutableMapOf<String, Any>()
        var start = 0
        for ((idx, name) in ATTR_ORDER.withIndex()) {
            val n = ATTR_SPLITS[idx]
            val pa = softmax(logitsA.copyOfRange(start, start + n))
            val pb = softmax(logitsB.copyOfRange(start, start + n))
            val probs = FloatArray(n) { (pa[it] + pb[it]) / 2f }
            var total = 0f
            for (v in probs) total += v
            var best = 0
            if (total > 0f) {
                for (i in probs.indices) {
                    probs[i] = probs[i] / total
                }
            }
            for (i in probs.indices) if (probs[i] > probs[best]) best = i
            start += n
            val vocab = ATTR_VOCABS.getValue(name)
            attrs[name] = mapOf(
                "label" to vocab[best],
                "confidence" to probs[best].toDouble(),
                "probabilities" to probs.map { it.toDouble() },
            )
        }
        return attrs
    }

    private fun runTissue(
        session: OrtSession,
        bitmap: Bitmap,
        woundMask: BooleanArray,
        tta: Boolean,
    ): Map<String, Any> {
        val input = preprocess(bitmap, TISSUE_SIZE)
        val hasMask = woundMask.any { it }
        val mass = DoubleArray(5)
        val variants = if (tta) {
            listOf(Pair(false, false), Pair(true, false), Pair(false, true), Pair(true, true))
        } else {
            listOf(Pair(false, false))
        }
        val shape = longArrayOf(1, 3, TISSUE_SIZE.toLong(), TISSUE_SIZE.toLong())
        for ((flipH, flipW) in variants) {
            val x = if (flipH || flipW) flipInput(input, TISSUE_SIZE, flipH, flipW) else input
            val tensor = OnnxTensor.createTensor(env, FloatBuffer.wrap(x), shape)
            try {
                val results = session.run(Collections.singletonMap("input", tensor))
                try {
                    @Suppress("UNCHECKED_CAST")
                    val out = results.get(0).value as Array<Array<Array<FloatArray>>>
                    val channels = out[0]
                    for (y in 0 until TISSUE_SIZE) {
                        val maskY = y * BINSEG_SIZE / TISSUE_SIZE
                        for (px in 0 until TISSUE_SIZE) {
                            val maskX = px * BINSEG_SIZE / TISSUE_SIZE
                            if (hasMask && !woundMask[maskY * BINSEG_SIZE + maskX]) continue
                            val oy = if (flipH) TISSUE_SIZE - 1 - y else y
                            val ox = if (flipW) TISSUE_SIZE - 1 - px else px
                            var m = channels[0][oy][ox]
                            for (c in 1 until 5) {
                                val v = channels[c][oy][ox]
                                if (v > m) m = v
                            }
                            var sum = 0.0
                            val probs = DoubleArray(5)
                            for (c in 0 until 5) {
                                val e = exp((channels[c][oy][ox] - m).toDouble())
                                probs[c] = e
                                sum += e
                            }
                            for (c in 0 until 5) mass[c] += probs[c] / sum
                        }
                    }
                } finally {
                    results.close()
                }
            } finally {
                tensor.close()
            }
        }
        val fg = mass[1] + mass[2] + mass[3] + mass[4]
        val denom = if (fg > 1e-9) fg else 1.0
        val pct = mutableMapOf<String, Any>()
        for (c in 1 until 5) {
            pct[TISSUE_CLASSES[c]] = mass[c] / denom * 100.0
        }
        return mapOf(
            "tissue_pct" to pct,
            "restricted_to_wound_mask" to hasMask,
        )
    }
}
