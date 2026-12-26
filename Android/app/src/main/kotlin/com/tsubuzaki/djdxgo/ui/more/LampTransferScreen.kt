package com.tsubuzaki.djdxgo.ui.more

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.PackageManager
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.QrCode2
import androidx.compose.material.icons.outlined.QrCodeScanner
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.transfer.LampIdentity
import com.tsubuzaki.djdxgo.transfer.LampKeyStore
import com.tsubuzaki.djdxgo.transfer.QRCode
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import java.util.concurrent.Executors
import kotlin.math.round

private enum class TransferMode { OVERVIEW, SENDING, RECEIVING }

@Composable
fun LampTransferScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    var identity by remember { mutableStateOf(LampKeyStore.load(context)) }
    var mode by remember { mutableStateOf(TransferMode.OVERVIEW) }
    var received by remember { mutableStateOf<LampIdentity?>(null) }
    var isReceivedInvalid by remember { mutableStateOf(false) }
    var isSaveFailed by remember { mutableStateOf(false) }

    fun save(newIdentity: LampIdentity) {
        if (LampKeyStore.save(context, newIdentity)) identity = newIdentity else isSaveFailed = true
    }

    BackHandler(enabled = mode != TransferMode.OVERVIEW) { mode = TransferMode.OVERVIEW }

    when (mode) {
        TransferMode.SENDING -> identity?.let { TransferCode(it) { mode = TransferMode.OVERVIEW } }
        TransferMode.RECEIVING -> TransferScanner(
            onScanned = { code ->
                mode = TransferMode.OVERVIEW
                val newIdentity = LampIdentity.fromTransferCode(code)
                if (newIdentity == null) isReceivedInvalid = true else received = newIdentity
            },
            onClose = { mode = TransferMode.OVERVIEW }
        )
        TransferMode.OVERVIEW -> DetailScaffold(title = stringResource(R.string.lamp_title), onBack = onBack) { padding ->
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                item { SectionHeader(stringResource(R.string.lamp_this_device)) }
                item {
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(modifier = Modifier.padding(16.dp)) {
                            val current = identity
                            if (current != null) {
                                SelectionContainer {
                                    Column {
                                        LabeledValue(stringResource(R.string.lamp_contributor_id), current.contributorId)
                                        HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp))
                                        LabeledValue(stringResource(R.string.lamp_deletion_code), current.deletionCode)
                                    }
                                }
                            } else {
                                Text(
                                    stringResource(R.string.lamp_no_identity),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                                FilledTonalButton(
                                    onClick = { save(LampIdentity.generate()) },
                                    modifier = Modifier.padding(top = 12.dp)
                                ) { Text(stringResource(R.string.lamp_create_identity)) }
                            }
                        }
                    }
                }
                item { SectionFooter(stringResource(R.string.lamp_identity_footer)) }
                item { SectionHeader(stringResource(R.string.lamp_transfer_header)) }
                item {
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = { mode = TransferMode.SENDING },
                                enabled = identity != null,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Icon(Icons.Outlined.QrCode2, contentDescription = null)
                                Text(stringResource(R.string.lamp_send), modifier = Modifier.padding(start = 8.dp))
                            }
                            FilledTonalButton(onClick = { mode = TransferMode.RECEIVING }, modifier = Modifier.fillMaxWidth()) {
                                Icon(Icons.Outlined.QrCodeScanner, contentDescription = null)
                                Text(stringResource(R.string.lamp_receive), modifier = Modifier.padding(start = 8.dp))
                            }
                        }
                    }
                }
                item { SectionFooter(stringResource(R.string.lamp_transfer_footer)) }
            }
        }
    }

    received?.let { newIdentity ->
        val replacing = identity != null && identity != newIdentity
        AlertDialog(
            onDismissRequest = { received = null },
            title = { Text(stringResource(R.string.lamp_received_title)) },
            text = {
                Text(
                    stringResource(R.string.lamp_received_message, newIdentity.contributorId) +
                        if (replacing) "\n\n" + stringResource(R.string.lamp_received_replace) else ""
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    save(newIdentity)
                    received = null
                }) {
                    Text(
                        stringResource(R.string.lamp_received_use),
                        color = if (replacing) MaterialTheme.colorScheme.error else Color.Unspecified
                    )
                }
            },
            dismissButton = { TextButton(onClick = { received = null }) { Text(stringResource(android.R.string.cancel)) } }
        )
    }
    if (isSaveFailed) {
        AlertDialog(
            onDismissRequest = { isSaveFailed = false },
            title = { Text(stringResource(R.string.lamp_save_failed)) },
            confirmButton = { TextButton(onClick = { isSaveFailed = false }) { Text(stringResource(android.R.string.ok)) } }
        )
    }
    if (isReceivedInvalid) {
        AlertDialog(
            onDismissRequest = { isReceivedInvalid = false },
            title = { Text(stringResource(R.string.lamp_receive_invalid)) },
            confirmButton = { TextButton(onClick = { isReceivedInvalid = false }) { Text(stringResource(android.R.string.ok)) } }
        )
    }
}

@Composable
private fun SectionHeader(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleMedium,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(top = 12.dp, start = 4.dp)
    )
}

@Composable
private fun SectionFooter(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(horizontal = 4.dp)
    )
}

@Composable
private fun LabeledValue(label: String, value: String) {
    Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Text(value, style = MaterialTheme.typography.bodyLarge, fontFamily = FontFamily.Monospace)
}

private fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

@Composable
private fun ImmersiveEffect(brighten: Boolean) {
    val view = LocalView.current
    val activity = LocalContext.current.findActivity()
    DisposableEffect(activity) {
        val window = activity?.window
        val controller = window?.let { WindowCompat.getInsetsController(it, view) }
        val previousBrightness = window?.attributes?.screenBrightness
        view.keepScreenOn = true
        controller?.hide(WindowInsetsCompat.Type.systemBars())
        if (brighten && window != null) {
            window.attributes = window.attributes.apply { screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_FULL }
        }
        onDispose {
            view.keepScreenOn = false
            controller?.show(WindowInsetsCompat.Type.systemBars())
            if (brighten && window != null && previousBrightness != null) {
                window.attributes = window.attributes.apply { screenBrightness = previousBrightness }
            }
        }
    }
}

@Composable
private fun CloseButton(onClose: () -> Unit, modifier: Modifier = Modifier) {
    FilledTonalIconButton(onClick = onClose, modifier = modifier.safeDrawingPadding().padding(12.dp)) {
        Icon(Icons.Default.Close, contentDescription = stringResource(android.R.string.cancel))
    }
}

@Composable
private fun TransferCode(identity: LampIdentity, onClose: () -> Unit) {
    val code = remember(identity) { QRCode.encode(identity.transferCode) }
    val description = stringResource(R.string.lamp_send_code)
    ImmersiveEffect(brighten = true)
    Box(modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .safeDrawingPadding()
                .padding(horizontal = 24.dp, vertical = 72.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically)
        ) {
            Canvas(
                modifier = Modifier
                    .widthIn(max = 320.dp)
                    .fillMaxWidth()
                    .aspectRatio(1f)
                    .background(Color.White, RoundedCornerShape(20.dp))
                    .padding(28.dp)
                    .semantics { contentDescription = description }
            ) {
                val module = size.width / code.width
                for (y in 0 until code.height) {
                    val top = round(y * module)
                    val bottom = round((y + 1) * module)
                    for (x in 0 until code.width) {
                        if (!code[x, y]) continue
                        val left = round(x * module)
                        drawRect(Color.Black, Offset(left, top), Size(round((x + 1) * module) - left, bottom - top))
                    }
                }
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                LabeledValue(stringResource(R.string.lamp_contributor_id), identity.contributorId)
            }
            Text(
                stringResource(R.string.lamp_send_hint),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodyMedium,
                textAlign = TextAlign.Center,
                modifier = Modifier.widthIn(max = 420.dp)
            )
        }
        CloseButton(onClose, Modifier.align(Alignment.TopEnd))
    }
}

@Composable
private fun TransferScanner(onScanned: (String) -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val currentOnScanned by rememberUpdatedState(onScanned)
    var hasPermission by remember {
        mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED)
    }
    var isDenied by remember { mutableStateOf(false) }
    var isUnavailable by remember { mutableStateOf(false) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        hasPermission = granted
        isDenied = !granted
    }
    val previewView = remember { PreviewView(context).apply { scaleType = PreviewView.ScaleType.FILL_CENTER } }

    ImmersiveEffect(brighten = false)
    LaunchedEffect(Unit) { if (!hasPermission) launcher.launch(Manifest.permission.CAMERA) }

    DisposableEffect(hasPermission) {
        if (!hasPermission) return@DisposableEffect onDispose {}
        val executor = Executors.newSingleThreadExecutor()
        val mainExecutor = ContextCompat.getMainExecutor(context)
        var isFinished = false
        val providerFuture = ProcessCameraProvider.getInstance(context)
        var provider: ProcessCameraProvider? = null
        providerFuture.addListener({
            if (isFinished) return@addListener
            val preview = Preview.Builder().build().also { it.setSurfaceProvider(previewView.surfaceProvider) }
            val analysis = ImageAnalysis.Builder()
                .setResolutionSelector(
                    ResolutionSelector.Builder()
                        .setResolutionStrategy(
                            ResolutionStrategy(
                                android.util.Size(1280, 720),
                                ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER
                            )
                        )
                        .build()
                )
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .build()
            analysis.setAnalyzer(executor) { image ->
                val code = image.use(::scannedCode) ?: return@setAnalyzer
                mainExecutor.execute {
                    if (!isFinished) {
                        isFinished = true
                        currentOnScanned(code)
                    }
                }
            }
            try {
                val cameraProvider = providerFuture.get().also { provider = it }
                cameraProvider.unbindAll()
                cameraProvider.bindToLifecycle(lifecycleOwner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
            } catch (_: Exception) {
                isUnavailable = true
            }
        }, mainExecutor)
        onDispose {
            isFinished = true
            provider?.unbindAll()
            executor.shutdown()
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(Color.Black)) {
        if (isUnavailable) {
            Text(
                stringResource(R.string.sessions_camera_unavailable_message),
                color = Color.White,
                textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.Center).padding(32.dp)
            )
        } else if (hasPermission) {
            AndroidView(factory = { previewView }, modifier = Modifier.fillMaxSize())
            Text(
                stringResource(R.string.lamp_receive_hint),
                color = Color.White,
                style = MaterialTheme.typography.bodyMedium,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .safeDrawingPadding()
                    .padding(24.dp)
                    .background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(20.dp))
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            )
        } else if (isDenied) {
            Text(
                stringResource(R.string.lamp_receive_camera_denied),
                color = Color.White,
                textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.Center).padding(32.dp)
            )
        }
        CloseButton(onClose, Modifier.align(Alignment.TopEnd))
    }
}

private fun scannedCode(image: ImageProxy): String? {
    val plane = image.planes[0]
    val luminance = ByteArray(plane.rowStride * image.height)
    plane.buffer.get(luminance, 0, minOf(luminance.size, plane.buffer.remaining()))
    return QRCode.decode(luminance, plane.rowStride, image.width, image.height)
}
