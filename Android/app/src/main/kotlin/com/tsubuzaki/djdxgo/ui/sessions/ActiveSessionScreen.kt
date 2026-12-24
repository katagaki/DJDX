package com.tsubuzaki.djdxgo.ui.sessions

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlaySource
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.ui.Routes
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.launch

private enum class SessionDialog { END, CAMERA_DENIED, CAMERA_UNAVAILABLE }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ActiveSessionScreen(
    store: PlaySessionStore,
    isCapturing: Boolean,
    onBack: () -> Unit,
    onNavigate: (String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sessions by store.sessions.collectAsState()
    val session = sessions?.firstOrNull { it.isActive }
    val game = session?.game ?: Game.IIDX_ARCADE
    val info by remember(session?.id) { session?.let { store.songInfo(it.game) } ?: emptyFlow() }
        .collectAsState(initial = null)
    val plays by remember(session?.id) { session?.let(store::plays) ?: emptyFlow() }.collectAsState(initial = null)
    var isCameraOpen by rememberSaveable { mutableStateOf(false) }
    var hasRequestedCapture by rememberSaveable { mutableStateOf(false) }
    var dialog by remember { mutableStateOf<SessionDialog?>(null) }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { isGranted ->
        if (isGranted) isCameraOpen = true else dialog = SessionDialog.CAMERA_DENIED
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            val resolver = context.applicationContext.contentResolver
            store.capture(CapturedPlaySource.PICKER) { resolver.openInputStream(uri)?.use { it.readBytes() } }
        }
    }
    fun openCamera() {
        val state = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA)
        if (state == PackageManager.PERMISSION_GRANTED) {
            isCameraOpen = true
        } else {
            permission.launch(Manifest.permission.CAMERA)
        }
    }

    LaunchedEffect(session?.id) { if (session != null) store.prewarm() }
    LaunchedEffect(Unit) {
        if (isCapturing && !hasRequestedCapture) {
            hasRequestedCapture = true
            openCamera()
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Scaffold(
            topBar = {
                CenterAlignedTopAppBar(
                    title = { Text(stringResource(R.string.sessions_active_title)) },
                    navigationIcon = {
                        IconButton(onClick = onBack) {
                            Icon(
                                Icons.Default.KeyboardArrowDown,
                                contentDescription = stringResource(R.string.sessions_minimize)
                            )
                        }
                    },
                    actions = {
                        IconButton(onClick = { dialog = SessionDialog.END }) {
                            Icon(Icons.Default.Close, contentDescription = stringResource(R.string.sessions_end))
                        }
                    }
                )
            },
            bottomBar = {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(16.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Button(onClick = ::openCamera, modifier = Modifier.weight(1f)) {
                        Icon(Icons.Default.CameraAlt, contentDescription = null, modifier = Modifier.size(20.dp))
                        Text(stringResource(R.string.sessions_capture), modifier = Modifier.padding(start = 8.dp))
                    }
                    FilledTonalButton(
                        onClick = {
                            picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        },
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(Icons.Default.PhotoLibrary, contentDescription = null, modifier = Modifier.size(20.dp))
                        Text(stringResource(R.string.sessions_import), modifier = Modifier.padding(start = 8.dp))
                    }
                }
            }
        ) { padding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding)
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(DesignMetrics.gap)
                ) {
                    MetricCard("TIME", session?.let { elapsedText(it.startDate) } ?: "--:--", Modifier.weight(1f))
                    MetricCard("PLAY COUNT", (plays?.size ?: 0).toString(), Modifier.weight(1f))
                }
                HorizontalDivider()
                val songInfo = info
                val loadedPlays = plays
                if (songInfo != null && !songInfo.hasSongNames) {
                    SongDataWarning(
                        game = game,
                        onClick = { onNavigate(Routes.EXTERNAL_DATA) },
                        modifier = Modifier.padding(16.dp)
                    )
                }
                if (loadedPlays != null && loadedPlays.isEmpty()) {
                    EmptyPlays(Modifier.weight(1f))
                } else if (loadedPlays != null && songInfo != null) {
                    LazyColumn(modifier = Modifier.weight(1f)) {
                        items(loadedPlays, key = { it.id }) { play ->
                            CapturedPlayRow(
                                play = play,
                                info = songInfo,
                                onClick = { onNavigate(Routes.capturedPlayEditor(play)) },
                                onDelete = { scope.launch { store.deletePlay(play.id) } }
                            )
                        }
                    }
                }
            }
        }
        if (isCameraOpen) {
            SessionCamera(
                onCapture = { data ->
                    isCameraOpen = false
                    store.capture(CapturedPlaySource.CAMERA) { data }
                },
                onCancel = { isCameraOpen = false },
                onUnavailable = {
                    isCameraOpen = false
                    dialog = SessionDialog.CAMERA_UNAVAILABLE
                }
            )
        }
    }

    when (dialog) {
        SessionDialog.END -> AlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(stringResource(R.string.sessions_end_confirm)) },
            text = { Text(stringResource(R.string.sessions_end_message)) },
            confirmButton = {
                TextButton(onClick = {
                    dialog = null
                    scope.launch {
                        store.endSession()
                        onBack()
                    }
                }) {
                    Text(stringResource(R.string.sessions_end), color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { dialog = null }) { Text(stringResource(R.string.shared_cancel)) }
                TextButton(onClick = {
                    dialog = null
                    onBack()
                }) { Text(stringResource(R.string.sessions_minimize)) }
            }
        )
        SessionDialog.CAMERA_DENIED -> MessageDialog(
            title = stringResource(R.string.sessions_camera_denied_title),
            message = stringResource(R.string.sessions_camera_denied_message),
            onDismiss = { dialog = null }
        )
        SessionDialog.CAMERA_UNAVAILABLE -> MessageDialog(
            title = stringResource(R.string.sessions_camera_unavailable_title),
            message = stringResource(R.string.sessions_camera_unavailable_message),
            onDismiss = { dialog = null }
        )
        null -> Unit
    }
}

@Composable
private fun MessageDialog(title: String, message: String, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(message) },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.shared_ok)) } }
    )
}

@Composable
private fun MetricCard(title: String, value: String, modifier: Modifier = Modifier) {
    RailCard(modifier = modifier) {
        Column(modifier = Modifier.padding(horizontal = DesignMetrics.cardPadding, vertical = 6.dp)) {
            CardLabel(title)
            Text(value, style = scoreline(24.sp), maxLines = 1)
        }
    }
}

@Composable
private fun EmptyPlays(modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically)
    ) {
        Icon(
            Icons.Default.CameraAlt,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(48.dp)
        )
        Text(
            stringResource(R.string.sessions_empty_title),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold
        )
        Text(
            stringResource(R.string.sessions_empty_message),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
    }
}
