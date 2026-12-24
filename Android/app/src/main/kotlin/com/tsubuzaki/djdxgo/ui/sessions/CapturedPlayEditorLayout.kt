package com.tsubuzaki.djdxgo.ui.sessions

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlayState
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.data.sessions.SessionPlay
import com.tsubuzaki.djdxgo.data.sessions.SuggestibleSong
import com.tsubuzaki.djdxgo.data.sessions.suggestedSongTitles
import com.tsubuzaki.djdxgo.ui.common.ChipGroup
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
internal fun <Play : SessionPlay> rememberDraft(playID: String, stored: Play?): MutableState<Play?> {
    val draft = remember(playID) { mutableStateOf<Play?>(null) }
    LaunchedEffect(stored) {
        if (stored == null) return@LaunchedEffect
        val current = draft.value
        if (current == null || stored.isInProgress || current.isInProgress) draft.value = stored
    }
    return draft
}

@Composable
internal fun CapturedPlayEditorLayout(
    store: PlaySessionStore,
    play: SessionPlay?,
    onAccept: () -> Unit,
    onBack: () -> Unit,
    form: @Composable ColumnScope.() -> Unit
) {
    val image by produceState<Bitmap?>(null, play?.id) { value = play?.let { store.image(it.id) } }
    val focusManager = LocalFocusManager.current

    DetailScaffold(title = stringResource(R.string.sessions_play_title), onBack = onBack) { padding ->
        if (play == null) return@DetailScaffold
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .imePadding()
        ) {
            val width = maxWidth
            val height = maxHeight
            val photo = image
            val ratio = photo?.let { it.width.toFloat() / it.height }
            val editor: @Composable (Modifier) -> Unit = { modifier ->
                Column(modifier = modifier) {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .alpha(if (play.isInProgress) 0.4f else 1f)
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = 16.dp)
                            .padding(bottom = 24.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                        content = form
                    )
                    EditorActions(
                        play = play,
                        canReprocess = photo != null,
                        onReprocess = {
                            focusManager.clearFocus()
                            store.reprocess(play.id)
                        },
                        onAccept = {
                            focusManager.clearFocus()
                            onAccept()
                        }
                    )
                }
            }
            if (width > height) {
                Row {
                    if (photo != null && ratio != null) {
                        ZoomableImage(
                            photo,
                            Modifier
                                .width(minOf(height * ratio, width / 2))
                                .fillMaxHeight()
                        )
                    }
                    editor(Modifier.weight(1f))
                }
            } else {
                Column {
                    if (photo != null && ratio != null) {
                        ZoomableImage(
                            photo,
                            Modifier
                                .fillMaxWidth()
                                .height(minOf(width / ratio, height / 2))
                        )
                    }
                    editor(Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun ZoomableImage(image: Bitmap, modifier: Modifier) {
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    Box(
        modifier = modifier
            .background(Color.Black)
            .clipToBounds()
            .pointerInput(image) {
                detectTransformGestures { centroid, pan, zoom, _ ->
                    val center = Offset(size.width / 2f, size.height / 2f)
                    val newScale = (scale * zoom).coerceIn(1f, 6f)
                    val focus = centroid - center
                    val moved = focus - (focus - offset) * (newScale / scale) + pan
                    val limit = Offset(center.x * (newScale - 1f), center.y * (newScale - 1f))
                    scale = newScale
                    offset = Offset(moved.x.coerceIn(-limit.x, limit.x), moved.y.coerceIn(-limit.y, limit.y))
                }
            }
    ) {
        Image(
            bitmap = image.asImageBitmap(),
            contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    translationX = offset.x
                    translationY = offset.y
                }
        )
    }
}

@Composable
private fun EditorActions(
    play: SessionPlay,
    canReprocess: Boolean,
    onReprocess: () -> Unit,
    onAccept: () -> Unit
) {
    HorizontalDivider()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        FilledTonalButton(
            onClick = onReprocess,
            enabled = canReprocess && !play.isInProgress,
            modifier = Modifier.weight(1f)
        ) {
            if (play.isInProgress) {
                CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
            } else {
                Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
            }
            ButtonLabel(stringResource(R.string.sessions_reprocess))
        }
        Button(
            onClick = onAccept,
            enabled = play.state == CapturedPlayState.NEEDS_REVIEW,
            modifier = Modifier.weight(1f)
        ) {
            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(18.dp))
            ButtonLabel(stringResource(R.string.sessions_accept_all))
        }
    }
}

@Composable
private fun ButtonLabel(text: String) {
    Text(text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 8.dp))
}

@Composable
internal fun AttentionMark(isVisible: Boolean) {
    if (!isVisible) return
    Icon(
        Icons.Default.Error,
        contentDescription = stringResource(R.string.sessions_needs_attention),
        tint = Palette.orange,
        modifier = Modifier.size(16.dp)
    )
}

@Composable
internal fun AttentionGroup(titleRes: Int, needsAttention: Boolean, content: @Composable () -> Unit) {
    ChipGroup(title = stringResource(titleRes)) {
        content()
        AttentionMark(needsAttention)
    }
}

@Composable
internal fun EditorRow(
    label: @Composable () -> Unit,
    needsAttention: Boolean,
    value: @Composable () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        label()
        AttentionMark(needsAttention)
        Spacer(modifier = Modifier.weight(1f))
        value()
    }
    HorizontalDivider()
}

@Composable
internal fun NumberField(
    value: Int,
    isEnabled: Boolean,
    onChange: (Int) -> Unit,
    maximumDigits: Int = 4,
    label: @Composable (Int) -> Unit
) {
    ValueField(
        value = value.toString(),
        isEnabled = isEnabled,
        width = if (maximumDigits > 5) 128.dp else 72.dp,
        keyboardType = KeyboardType.Number,
        accepts = { text -> text.length <= maximumDigits && text.all { it in '0'..'9' } },
        normalized = { (it.toIntOrNull() ?: 0).toString() },
        onChange = { onChange(it.toInt()) }
    ) { label(value) }
}

@Composable
internal fun ValueField(
    value: String,
    isEnabled: Boolean,
    width: Dp,
    keyboardType: KeyboardType,
    accepts: (String) -> Boolean,
    normalized: (String) -> String,
    onChange: (String) -> Unit,
    label: @Composable () -> Unit
) {
    val focusRequester = remember { FocusRequester() }
    var isFocused by remember { mutableStateOf(false) }
    var field by remember { mutableStateOf(TextFieldValue(value)) }
    LaunchedEffect(value, isFocused) {
        if (!isFocused || normalized(field.text) != value) field = TextFieldValue(value)
    }
    Box(
        modifier = Modifier
            .widthIn(min = 72.dp)
            .clickable(enabled = isEnabled) { focusRequester.requestFocus() },
        contentAlignment = Alignment.CenterEnd
    ) {
        BasicTextField(
            value = field,
            onValueChange = { new ->
                if (!accepts(new.text)) return@BasicTextField
                val isChanged = new.text != field.text
                field = new
                if (isChanged) onChange(normalized(new.text))
            },
            enabled = isEnabled,
            singleLine = true,
            textStyle = scoreline(LineSize.title3).copy(color = LocalContentColor.current, textAlign = TextAlign.End),
            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
            modifier = Modifier
                .width(width)
                .alpha(if (isFocused) 1f else 0f)
                .focusRequester(focusRequester)
                .onFocusChanged {
                    if (it.isFocused && !isFocused) field = field.copy(selection = TextRange(0, field.text.length))
                    isFocused = it.isFocused
                }
        )
        if (!isFocused) label()
    }
}

@Composable
internal fun <Song : SuggestibleSong> SongField(
    title: String,
    candidates: List<Song>,
    isEnabled: Boolean,
    needsAttention: Boolean,
    style: TextStyle,
    isPreferred: (Song) -> Boolean = { true },
    onChange: (String) -> Unit
) {
    val focusManager = LocalFocusManager.current
    var isFocused by remember { mutableStateOf(false) }
    var text by remember { mutableStateOf(title) }
    var suggestions by remember { mutableStateOf(emptyList<String>()) }

    LaunchedEffect(title) { if (text != title) text = title }
    LaunchedEffect(text, isFocused, candidates) {
        val needle = text.compact
        if (!isFocused || needle.length < 2) {
            suggestions = emptyList()
            return@LaunchedEffect
        }
        delay(150)
        suggestions = withContext(Dispatchers.Default) { suggestedSongTitles(needle, candidates, isPreferred) }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f))
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            BasicTextField(
                value = text,
                onValueChange = {
                    text = it
                    onChange(it)
                },
                enabled = isEnabled,
                singleLine = true,
                textStyle = style,
                cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                decorationBox = { field ->
                    if (text.isEmpty()) {
                        Text(
                            stringResource(R.string.sessions_song),
                            style = style,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    field()
                },
                modifier = Modifier
                    .weight(1f)
                    .onFocusChanged { isFocused = it.isFocused }
            )
            AttentionMark(needsAttention)
        }
        suggestions.forEach { suggestion ->
            HorizontalDivider()
            Text(
                suggestion,
                style = style,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable {
                        text = suggestion
                        onChange(suggestion)
                        focusManager.clearFocus()
                    }
                    .padding(horizontal = 12.dp, vertical = 14.dp)
            )
        }
    }
}
