package dev.nairolf.schulpult.nativepreview

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

internal class QrDecoder {
    private val reader = MultiFormatReader().apply {
        setHints(mapOf(
            DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
            DecodeHintType.TRY_HARDER to true,
        ))
    }

    fun decode(buffer: ByteBuffer, width: Int, height: Int, rowStride: Int, pixelStride: Int): String? {
        val base = buffer.position()
        val pixels = ByteArray(width * height)
        for (row in 0 until height) {
            for (column in 0 until width) {
                pixels[row * width + column] = buffer.get(base + row * rowStride + column * pixelStride)
            }
        }
        val source = PlanarYUVLuminanceSource(pixels, width, height, 0, 0, width, height, false)
        return try {
            reader.decodeWithState(BinaryBitmap(HybridBinarizer(source))).text
        } catch (_: ReaderException) {
            null
        } finally {
            reader.reset()
        }
    }
}

@Composable
fun QrCamera(english: Boolean, onResult: (String) -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    var granted by remember { mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) }
    var denied by remember { mutableStateOf(false) }
    var cameraError by remember { mutableStateOf(false) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted = it; denied = !it }
    val currentResult by rememberUpdatedState(onResult)
    LaunchedEffect(Unit) { if (!granted) permission.launch(Manifest.permission.CAMERA) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (granted && !cameraError) {
            val previewView = remember { PreviewView(context) }
            DisposableEffect(owner, previewView) {
                val executor = Executors.newSingleThreadExecutor()
                val decoder = QrDecoder()
                val handled = AtomicBoolean(false)
                val providerFuture = ProcessCameraProvider.getInstance(context)
                var provider: ProcessCameraProvider? = null
                var preview: Preview? = null
                var analysis: ImageAnalysis? = null
                val disposed = AtomicBoolean(false)
                providerFuture.addListener({
                    if (!disposed.get()) try {
                        provider = providerFuture.get()
                        preview = Preview.Builder().build().also { it.surfaceProvider = previewView.surfaceProvider }
                        analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build().also { useCase ->
                            useCase.setAnalyzer(executor) { frame ->
                                try {
                                    if (!handled.get() && !disposed.get()) {
                                        val plane = frame.planes[0]
                                        val value = decoder.decode(plane.buffer, frame.width, frame.height, plane.rowStride, plane.pixelStride)
                                        if (value != null && handled.compareAndSet(false, true)) {
                                            ContextCompat.getMainExecutor(context).execute { if (!disposed.get()) currentResult(value) }
                                        }
                                    }
                                } finally { frame.close() }
                            }
                        }
                        provider!!.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
                    } catch (_: Exception) { cameraError = true }
                }, ContextCompat.getMainExecutor(context))
                onDispose {
                    disposed.set(true)
                    analysis?.clearAnalyzer()
                    provider?.unbind(preview, analysis)
                    executor.shutdown()
                }
            }
            AndroidView(factory = { previewView }, modifier = Modifier.fillMaxWidth().height(280.dp))
            Text(if (english) "Point the camera at the WebUntis QR code." else "Kamera auf den WebUntis-QR-Code richten.")
        } else if (denied || cameraError) {
            Text(if (english) "Camera unavailable. You can paste the QR link below." else "Kamera nicht verfügbar. Du kannst den QR-Link unten einfügen.")
        }
        TextButton(onClick = onClose) { Text(if (english) "Close camera" else "Kamera schließen") }
    }
}
