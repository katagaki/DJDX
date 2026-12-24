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
import androidx.compose.runtime.collectAsState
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.compact
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlayState
import com.tsubuzaki.djdxgo.data.sessions.IIDXSongCandidate
import com.tsubuzaki.djdxgo.data.sessions.PlaySessionStore
import com.tsubuzaki.djdxgo.data.sessions.suggestedSongTitles
import com.tsubuzaki.djdxgo.ui.common.BadgeFilterChip
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.ChipGroup
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.LevelNumber
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.TextFilterChip
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgment
import com.tsubuzaki.djdxgo.ui.iidx.IIDXJudgmentLabel
import com.tsubuzaki.djdxgo.ui.iidx.IIDXScoreText
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
fun CapturedPlayEditorScreen(store: PlaySessionStore, playID: String, onBack: () -> Unit) {
    val stored by remember(playID) { store.play(playID) }.collectAsState(initial = null)
    val info by store.songInfo.collectAsState(initial = null)
    val image by produceState<Bitmap?>(null, playID) { value = store.image(playID) }
    var draft by remember(playID) { mutableStateOf<CapturedPlay?>(null) }
    val focusManager = LocalFocusManager.current

    LaunchedEffect(stored) {
        val latest = stored ?: return@LaunchedEffect
        if (draft == null || latest.isInProgress || draft?.isInProgress == true) draft = latest
    }

    val current = draft
    fun update(play: CapturedPlay) {
        draft = play.copy(state = CapturedPlayState.DONE, miss = play.bad + play.poor)
            .also(store::save)
    }

    DetailScaffold(title = stringResource(R.string.sessions_play_title), onBack = onBack) { padding ->
        if (current == null) return@DetailScaffold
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
            val form: @Composable (Modifier) -> Unit = { modifier ->
                Column(modifier = modifier) {
                    EditorForm(
                        play = current,
                        candidates = info?.candidates.orEmpty(),
                        onUpdate = ::update,
                        modifier = Modifier
                            .weight(1f)
                            .alpha(if (current.isInProgress) 0.4f else 1f)
                    )
                    EditorActions(
                        play = current,
                        canReprocess = photo != null,
                        onReprocess = {
                            focusManager.clearFocus()
                            store.reprocess(playID)
                        },
                        onAccept = {
                            focusManager.clearFocus()
                            update(current)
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
                    form(Modifier.weight(1f))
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
                    form(Modifier.weight(1f))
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
    play: CapturedPlay,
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
private fun EditorForm(
    play: CapturedPlay,
    candidates: List<IIDXSongCandidate>,
    onUpdate: (CapturedPlay) -> Unit,
    modifier: Modifier = Modifier
) {
    val needsReview = play.state == CapturedPlayState.NEEDS_REVIEW || play.state == CapturedPlayState.FAILED
    val isEnabled = !play.isInProgress
    val update: (CapturedPlay) -> Unit = { if (isEnabled) onUpdate(it) }
    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp)
            .padding(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        SectionHeader(title = stringResource(R.string.sessions_section_chart), inset = 0.dp)
        SongField(
            title = play.songTitle.orEmpty(),
            playType = play.playType,
            candidates = candidates,
            isEnabled = isEnabled,
            needsAttention = needsReview && play.matchedSongID == null,
            onChange = { update(play.copy(songTitle = it.ifEmpty { null })) }
        )
        AttentionGroup(R.string.scores_filter_level, needsReview && play.level == null) {
            IIDXLevel.entries.forEach { level ->
                BadgeFilterChip(
                    isOn = play.level == level,
                    isDimmed = play.level != null && play.level != level,
                    fill = IIDXColors.levelColor(level),
                    onClick = { update(play.copy(level = level)) }
                ) {
                    Text(level.name, fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White)
                }
            }
        }
        AttentionGroup(R.string.scores_filter_difficulty, needsReview && play.difficulty <= 0) {
            (1..12).forEach { difficulty ->
                BadgeFilterChip(
                    isOn = play.difficulty == difficulty,
                    isDimmed = play.difficulty > 0 && play.difficulty != difficulty,
                    onClick = { update(play.copy(difficulty = difficulty)) }
                ) {
                    LevelNumber(level = difficulty.toString(), size = 16.dp)
                }
            }
        }
        AttentionGroup(R.string.sessions_play_type, false) {
            IIDXPlayType.entries.forEach { type ->
                TextFilterChip(
                    text = type.displayName,
                    isOn = play.playType == type,
                    onClick = { update(play.copy(playType = type)) }
                )
            }
        }
        SectionHeader(title = stringResource(R.string.sessions_section_result), inset = 0.dp)
        AttentionGroup(
            R.string.scores_filter_clear_type,
            needsReview && play.clearType == IIDXClearType.NO_PLAY.value
        ) {
            IIDXClearType.ascending.reversed().forEach { type ->
                BadgeFilterChip(
                    isOn = play.clearType == type.value,
                    isDimmed = play.clearType != type.value,
                    onClick = { update(play.copy(clearType = type.value)) }
                ) {
                    IIDXClearTypeText(clearType = type.value, style = playline(12.sp))
                }
            }
        }
        AttentionGroup(R.string.scores_filter_dj_level, needsReview && play.djLevel == IIDXDJLevel.NONE.value) {
            IIDXDJLevel.sorted.reversed().forEach { level ->
                BadgeFilterChip(
                    isOn = play.djLevel == level.value,
                    isDimmed = play.djLevel != IIDXDJLevel.NONE.value && play.djLevel != level.value,
                    onClick = { update(play.copy(djLevel = level.value)) }
                ) {
                    IIDXDJLevelText(djLevel = level.value, style = playline(14.sp))
                }
            }
        }
        Column {
            HorizontalDivider()
            EditorRow(
                label = { CardLabel(stringResource(R.string.sessions_score)) },
                needsAttention = needsReview && play.exScore <= 0
            ) {
                NumberField(play.exScore, isEnabled, { update(play.copy(exScore = it)) }) {
                    IIDXScoreText(it, size = LineSize.title3)
                }
            }
            val isMissingJudgments = needsReview && play.perfectGreat + play.great <= 0
            JudgmentRow(IIDXJudgment.PERFECT_GREAT, play.perfectGreat, isEnabled, isMissingJudgments) {
                update(play.copy(perfectGreat = it))
            }
            JudgmentRow(IIDXJudgment.GREAT, play.great, isEnabled, isMissingJudgments) {
                update(play.copy(great = it))
            }
            JudgmentRow(IIDXJudgment.GOOD, play.good, isEnabled) { update(play.copy(good = it)) }
            JudgmentRow(IIDXJudgment.BAD, play.bad, isEnabled) { update(play.copy(bad = it)) }
            JudgmentRow(IIDXJudgment.POOR, play.poor, isEnabled) { update(play.copy(poor = it)) }
        }
    }
}

@Composable
private fun AttentionMark(isVisible: Boolean) {
    if (!isVisible) return
    Icon(
        Icons.Default.Error,
        contentDescription = stringResource(R.string.sessions_needs_attention),
        tint = Palette.orange,
        modifier = Modifier.size(16.dp)
    )
}

@Composable
private fun AttentionGroup(titleRes: Int, needsAttention: Boolean, content: @Composable () -> Unit) {
    ChipGroup(title = stringResource(titleRes)) {
        content()
        AttentionMark(needsAttention)
    }
}

@Composable
private fun EditorRow(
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
private fun JudgmentRow(
    judgment: IIDXJudgment,
    value: Int,
    isEnabled: Boolean,
    needsAttention: Boolean = false,
    onChange: (Int) -> Unit
) {
    EditorRow(label = { IIDXJudgmentLabel(judgment, 20.dp) }, needsAttention = needsAttention) {
        NumberField(value, isEnabled, onChange) { IIDXJudgmentLabel(judgment, 22.dp, text = it.toString()) }
    }
}

@Composable
private fun NumberField(
    value: Int,
    isEnabled: Boolean,
    onChange: (Int) -> Unit,
    label: @Composable (Int) -> Unit
) {
    val focusRequester = remember { FocusRequester() }
    var isFocused by remember { mutableStateOf(false) }
    var field by remember { mutableStateOf(TextFieldValue(value.toString())) }
    LaunchedEffect(value, isFocused) {
        if (!isFocused || (field.text.toIntOrNull() ?: 0) != value) field = TextFieldValue(value.toString())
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
                if (new.text.length > 4 || !new.text.all { it in '0'..'9' }) return@BasicTextField
                val isChanged = new.text != field.text
                field = new
                if (isChanged) onChange(new.text.toIntOrNull() ?: 0)
            },
            enabled = isEnabled,
            singleLine = true,
            textStyle = scoreline(LineSize.title3).copy(color = LocalContentColor.current, textAlign = TextAlign.End),
            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier
                .width(72.dp)
                .alpha(if (isFocused) 1f else 0f)
                .focusRequester(focusRequester)
                .onFocusChanged {
                    if (it.isFocused && !isFocused) field = field.copy(selection = TextRange(0, field.text.length))
                    isFocused = it.isFocused
                }
        )
        if (!isFocused) label(value)
    }
}

@Composable
private fun SongField(
    title: String,
    playType: IIDXPlayType,
    candidates: List<IIDXSongCandidate>,
    isEnabled: Boolean,
    needsAttention: Boolean,
    onChange: (String) -> Unit
) {
    val focusManager = LocalFocusManager.current
    var isFocused by remember { mutableStateOf(false) }
    var text by remember { mutableStateOf(title) }
    var suggestions by remember { mutableStateOf(emptyList<String>()) }
    val style: TextStyle = MaterialTheme.typography.bodyLarge.gameFont(GameFontWidth.COMPRESSED)
        .copy(fontWeight = FontWeight.Black, color = LocalContentColor.current)

    LaunchedEffect(title) { if (text != title) text = title }
    LaunchedEffect(text, playType, isFocused, candidates) {
        val needle = text.compact
        if (!isFocused || needle.length < 2) {
            suggestions = emptyList()
            return@LaunchedEffect
        }
        delay(150)
        suggestions = withContext(Dispatchers.Default) { suggestedSongTitles(needle, playType, candidates) }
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
