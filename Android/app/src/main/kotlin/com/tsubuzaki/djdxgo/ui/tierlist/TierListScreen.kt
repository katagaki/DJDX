package com.tsubuzaki.djdxgo.ui.tierlist

import android.content.ClipData
import android.content.Intent
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.draganddrop.dragAndDropSource
import androidx.compose.foundation.draganddrop.dragAndDropTarget
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.DragAndDropTransferData
import androidx.compose.ui.draganddrop.mimeTypes
import androidx.compose.ui.draganddrop.toAndroidDragEvent
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.AppContainer
import android.graphics.Bitmap
import android.widget.Toast
import androidx.compose.runtime.rememberCoroutineScope
import androidx.core.content.FileProvider
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.ui.common.BadgeFilterChip
import com.tsubuzaki.djdxgo.ui.common.LevelBadge
import com.tsubuzaki.djdxgo.ui.common.LevelBadgeLayout
import com.tsubuzaki.djdxgo.ui.common.LevelNumber
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.cardFillColor
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.playline
import java.io.File
import kotlinx.coroutines.launch
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.tierlist.TierList
import com.tsubuzaki.djdxgo.data.tierlist.TierListKey
import com.tsubuzaki.djdxgo.data.tierlist.TierListShare
import com.tsubuzaki.djdxgo.data.tierlist.TierListTier
import com.tsubuzaki.djdxgo.ui.common.DetailScaffold
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.common.OutlinedText
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val CHART_MIME_TYPE = "text/plain"

private fun tierColor(tier: TierListTier): Color = when (tier) {
    TierListTier.S -> Color(0xFFFF8080)
    TierListTier.A -> Color(0xFFFFBF80)
    TierListTier.B -> Color(0xFFFFDF80)
    TierListTier.C -> Color(0xFFFFFF80)
    TierListTier.D -> Color(0xFFBFFF80)
    TierListTier.E -> Color(0xFF80FFBF)
    TierListTier.F -> Color(0xFF80BFFF)
}

@Composable
fun TierListScreen(
    container: AppContainer,
    initialGame: Game,
    initialPlayType: String,
    initialShare: TierListShare?,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val darkTheme = isSystemInDarkTheme()
    val store = container.tierListStore
    val lists by store.lists.collectAsState()

    var game by remember { mutableStateOf(initialShare?.game?.let(::gameForTierListCode) ?: initialGame) }
    var playType by remember { mutableStateOf(initialShare?.playType?.takeIf { it.isNotEmpty() } ?: initialPlayType) }
    var level by remember { mutableStateOf(initialShare?.level.orEmpty()) }
    var charts by remember { mutableStateOf<List<TierListChart>>(emptyList()) }
    var isLoading by remember { mutableStateOf(true) }
    var pendingShare by remember { mutableStateOf(initialShare) }
    var isConfirmingReset by remember { mutableStateOf(false) }
    var isMenuExpanded by remember { mutableStateOf(false) }
    var searchTerm by remember { mutableStateOf("") }

    val activePlayType = game.tierListPlayType(playType)
    val key = TierListKey(game.tierListCode, activePlayType, level)
    val list = lists[key.storageKey] ?: TierList()
    val levelPrefix = "${game.tierListCode}/${key.playType}/"
    val levels = (charts.map { it.level } + lists.keys.filter { it.startsWith(levelPrefix) }
        .map { it.removePrefix(levelPrefix) })
        .distinct()
        .sortedWith(compareBy({ tierListLevelSortKey(it).first }, { it }))
    val chartsAtLevel = charts.filter { it.level == level }.associateBy { it.id }
    val term = searchTerm.trim()
    val matchesSearch: (TierListChart) -> Boolean = { term.isEmpty() || it.title.contains(term, ignoreCase = true) }
    val unplaced = chartsAtLevel.values.filter { list.tierOf(it.id) == null && matchesSearch(it) }
        .sortedBy { it.title.lowercase() }

    LaunchedEffect(game, activePlayType, darkTheme) {
        isLoading = true
        charts = withContext(Dispatchers.IO) { loadTierListCharts(container, game, activePlayType, darkTheme) }
        isLoading = false
    }

    LaunchedEffect(levels) {
        if (level !in levels) level = levels.lastOrNull().orEmpty()
    }

    fun place(id: String, tier: TierListTier?, beforeID: String?) {
        store.update(key) { it.placing(id, tier, beforeID) }
    }

    fun share() {
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, TierListShare.from(key, list).url)
        }
        context.startActivity(Intent.createChooser(intent, null))
    }

    val scope = rememberCoroutineScope()
    val imageHeading = stringResource(R.string.tier_list_title)
    val imageFailedMessage = stringResource(R.string.share_card_failed)
    fun shareImage() {
        val title = listOf(game.shortName, key.playType, "LEVEL $level").filter { it.isNotEmpty() }.joinToString(" ")
        val tiers = TierListTier.entries.map { tier ->
            tier to list.charts(tier).map { chartsAtLevel[it] ?: placeholderTierListChart(it, level, game) }
        }
        scope.launch {
            val uri = withContext(Dispatchers.IO) {
                runCatching {
                    val bitmap = TierListImage.render(imageHeading, title, tiers, ::tierColor)
                    val directory = File(context.cacheDir, "exports").apply { mkdirs() }
                    val file = File(directory, "TierList-${System.currentTimeMillis() / 1000}.png")
                    file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
                    FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
                }.getOrNull()
            }
            if (uri == null) {
                Toast.makeText(context, imageFailedMessage, Toast.LENGTH_SHORT).show()
                return@launch
            }
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(Intent.createChooser(intent, null))
        }
    }

    DetailScaffold(
        title = stringResource(R.string.tier_list_title),
        onBack = onBack,
        actions = {
            Box {
                IconButton(onClick = { isMenuExpanded = true }) {
                    Icon(Icons.Default.Share, contentDescription = stringResource(R.string.tier_list_share))
                }
                DropdownMenu(expanded = isMenuExpanded, onDismissRequest = { isMenuExpanded = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.tier_list_share_link)) },
                        enabled = !list.isEmpty,
                        onClick = { isMenuExpanded = false; share() }
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.tier_list_share_image)) },
                        enabled = !list.isEmpty,
                        onClick = { isMenuExpanded = false; shareImage() }
                    )
                    HorizontalDivider()
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.tier_list_reset)) },
                        enabled = !list.isEmpty,
                        onClick = { isMenuExpanded = false; isConfirmingReset = true }
                    )
                }
            }
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GamePicker(game = game, onSelect = { game = it })
                if (game.supportsTierListPlayType) {
                    SingleChoiceSegmentedButtonRow {
                        val playTypes = game.tierListPlayTypes
                        playTypes.forEachIndexed { index, value ->
                            SegmentedButton(
                                selected = activePlayType == value,
                                onClick = { playType = value },
                                shape = SegmentedButtonDefaults.itemShape(index, playTypes.size)
                            ) { Text(value) }
                        }
                    }
                }
            }
            OutlinedTextField(
                value = searchTerm,
                onValueChange = { searchTerm = it },
                modifier = Modifier.fillMaxWidth(),
                placeholder = { Text(stringResource(R.string.games_search_hint)) },
                leadingIcon = { Icon(Icons.Outlined.Search, contentDescription = null) },
                trailingIcon = {
                    if (searchTerm.isNotEmpty()) {
                        IconButton(onClick = { searchTerm = "" }) {
                            Icon(Icons.Outlined.Close, contentDescription = stringResource(R.string.games_clear_search))
                        }
                    }
                },
                singleLine = true
            )
            if (levels.isNotEmpty()) {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(levels) { value ->
                        BadgeFilterChip(
                            isOn = level == value,
                            isDimmed = level != value,
                            onClick = { level = value }
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp)
                            ) {
                                Text(
                                    "LEVEL",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Black,
                                    color = Color.White.copy(alpha = 0.7f)
                                )
                                LevelNumber(level = value, size = 16.dp)
                            }
                        }
                    }
                }
            }
            when {
                isLoading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
                charts.isEmpty() && list.isEmpty -> Column(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(stringResource(R.string.tier_list_no_data_title), style = MaterialTheme.typography.titleMedium)
                    Text(
                        stringResource(R.string.tier_list_no_data_message),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                else -> {
                    TierListTier.entries.forEach { tier ->
                        TierRow(
                            tier = tier,
                            charts = list.charts(tier)
                                .map { chartsAtLevel[it] ?: placeholderTierListChart(it, level, game) }
                                .filter(matchesSearch),
                            onPlace = ::place
                        )
                    }
                    Spacer(Modifier.height(8.dp))
                    SectionHeader(title = stringResource(R.string.tier_list_unplaced, unplaced.size), inset = 0.dp)
                    TierRow(tier = null, charts = unplaced, onPlace = ::place)
                    Text(
                        stringResource(R.string.tier_list_hint),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }

    pendingShare?.let { share ->
        val gameName = gameForTierListCode(share.game)?.shortName ?: share.game
        val description = listOf(gameName, share.playType, "LEVEL ${share.level}").filter { it.isNotEmpty() }.joinToString(" ")
        AlertDialog(
            onDismissRequest = { pendingShare = null },
            title = { Text(stringResource(R.string.tier_list_import_title)) },
            text = { Text(stringResource(R.string.tier_list_import_message, description)) },
            confirmButton = {
                TextButton(onClick = {
                    gameForTierListCode(share.game)?.let { game = it }
                    if (share.playType.isNotEmpty()) playType = share.playType
                    level = share.level
                    store.replace(share.key, TierList(share.tiers))
                    pendingShare = null
                }) { Text(stringResource(R.string.tier_list_import_replace)) }
            },
            dismissButton = {
                TextButton(onClick = { pendingShare = null }) { Text(stringResource(R.string.tier_list_cancel)) }
            }
        )
    }

    if (isConfirmingReset) {
        AlertDialog(
            onDismissRequest = { isConfirmingReset = false },
            title = { Text(stringResource(R.string.tier_list_reset_title)) },
            confirmButton = {
                TextButton(onClick = {
                    isConfirmingReset = false
                    store.replace(key, TierList())
                }) { Text(stringResource(R.string.tier_list_reset_confirm)) }
            },
            dismissButton = {
                TextButton(onClick = { isConfirmingReset = false }) { Text(stringResource(R.string.tier_list_cancel)) }
            }
        )
    }
}

@Composable
private fun GamePicker(game: Game, onSelect: (Game) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { expanded = true }) {
            Text(game.shortName)
            Icon(Icons.Default.ArrowDropDown, contentDescription = null)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            Game.entries.forEach { option ->
                DropdownMenuItem(
                    text = { Text(option.shortName) },
                    onClick = { expanded = false; onSelect(option) }
                )
            }
        }
    }
}

private fun chartIDs(event: DragAndDropEvent): List<String> {
    val clip = event.toAndroidDragEvent().clipData ?: return emptyList()
    return (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).text?.toString() }
}

private class ChartDropTarget(
    private val onDropIDs: (List<String>) -> Unit,
    private val onTargeted: (Boolean) -> Unit = {}
) : DragAndDropTarget {
    override fun onDrop(event: DragAndDropEvent): Boolean {
        onTargeted(false)
        val ids = chartIDs(event)
        if (ids.isEmpty()) return false
        onDropIDs(ids)
        return true
    }

    override fun onEntered(event: DragAndDropEvent) = onTargeted(true)
    override fun onExited(event: DragAndDropEvent) = onTargeted(false)
    override fun onEnded(event: DragAndDropEvent) = onTargeted(false)
}

@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
private fun TierRow(
    tier: TierListTier?,
    charts: List<TierListChart>,
    onPlace: (String, TierListTier?, String?) -> Unit
) {
    var isTargeted by remember { mutableStateOf(false) }
    val rowTarget = remember(tier, onPlace) {
        ChartDropTarget({ ids -> ids.forEach { onPlace(it, tier, null) } }, { isTargeted = it })
    }
    val acceptsCharts: (DragAndDropEvent) -> Boolean = { event ->
        event.mimeTypes().contains(CHART_MIME_TYPE)
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(IntrinsicSize.Min)
            .background(
                if (isTargeted) MaterialTheme.colorScheme.primaryContainer
                else cardFillColor()
            )
            .dragAndDropTarget(shouldStartDragAndDrop = acceptsCharts, target = rowTarget)
    ) {
        if (tier != null) {
            Box(
                modifier = Modifier
                    .width(44.dp)
                    .fillMaxHeight()
                    .background(tierColor(tier)),
                contentAlignment = Alignment.Center
            ) {
                Text(tier.code, fontSize = 22.sp, fontWeight = FontWeight.Black, color = Color.Black)
            }
        }
        FlowRow(
            modifier = Modifier
                .weight(1f)
                .heightIn(min = 60.dp)
                .padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            charts.forEach { chart ->
                val tileTarget = remember(chart.id, tier, onPlace) {
                    ChartDropTarget({ ids -> ids.filter { it != chart.id }.forEach { onPlace(it, tier, chart.id) } })
                }
                TierTile(
                    chart = chart,
                    modifier = Modifier
                        .dragAndDropSource { _ ->
                            DragAndDropTransferData(ClipData.newPlainText("chart", chart.id))
                        }
                        .dragAndDropTarget(shouldStartDragAndDrop = acceptsCharts, target = tileTarget)
                )
            }
        }
    }
}

@Composable
private fun TierTile(
    chart: TierListChart,
    modifier: Modifier = Modifier
) {
    val darkTheme = isSystemInDarkTheme()
    Box(modifier = modifier) {
        Row(
            modifier = Modifier
                .width(156.dp)
                .height(IntrinsicSize.Min)
                .clip(RoundedCornerShape(6.dp))
                .background(MaterialTheme.colorScheme.surfaceContainerHighest)
                .border(1.dp, chart.lampColor.copy(alpha = 0.5f), RoundedCornerShape(6.dp))
        ) {
            Box(
                Modifier
                    .width(5.dp)
                    .fillMaxHeight()
                    .background(chart.lampColor)
            )
            val iidxLevel = chart.iidxLevel
            Column(modifier = Modifier.padding(horizontal = 6.dp, vertical = 4.dp)) {
                if (iidxLevel != null) {
                    OutlinedText(
                        text = chart.title,
                        style = MaterialTheme.typography.bodyMedium.gameFont(GameFontWidth.COMPRESSED),
                        fontWeight = FontWeight.Black,
                        fill = IIDXColors.rowTitleBrush(chart.songVersion, iidxLevel, darkTheme),
                        outline = IIDXColors.rowTitleStrokeColor(chart.songVersion, iidxLevel, darkTheme),
                        outlineWidth = if (darkTheme) 0.35.dp else 0.5.dp,
                        squashed = true
                    )
                } else {
                    Text(
                        chart.title,
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Bold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TierLevelLabel(chart = chart, darkTheme = darkTheme, modifier = Modifier.weight(1f))
                    if (chart.grade.isNotEmpty()) {
                        if (iidxLevel != null) {
                            IIDXDJLevelText(djLevel = chart.grade, style = playline(LineSize.caption))
                        } else {
                            Text(
                                chart.grade,
                                color = chart.gradeColor,
                                style = playline(LineSize.caption),
                                maxLines = 1
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TierLevelLabel(chart: TierListChart, darkTheme: Boolean, modifier: Modifier = Modifier) {
    Box(modifier = modifier) {
        LevelBadge(
            name = chart.iidxLevel?.name ?: chart.difficultyLabel,
            level = chart.level,
            tint = chart.iidxLevel?.let { IIDXColors.levelColor(it) } ?: chart.difficultyColor,
            layout = LevelBadgeLayout.COMPACT
        )
    }
}
