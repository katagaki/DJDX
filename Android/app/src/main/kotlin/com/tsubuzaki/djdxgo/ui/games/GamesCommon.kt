package com.tsubuzaki.djdxgo.ui.games

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import com.tsubuzaki.djdxgo.ui.theme.GameFontWidth
import com.tsubuzaki.djdxgo.ui.theme.gameFont
import com.tsubuzaki.djdxgo.ui.common.OutlinedText
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Sort
import androidx.compose.material.icons.outlined.ArrowDownward
import androidx.compose.material.icons.outlined.ArrowUpward
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.material.icons.outlined.Share
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.ui.analytics.rememberHiddenSuggestionCards
import com.tsubuzaki.djdxgo.ui.common.BadgeFilterChip
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.ChipGroup
import com.tsubuzaki.djdxgo.ui.common.LevelNumber
import com.tsubuzaki.djdxgo.ui.common.MetaDivider
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.common.TextFilterChip
import com.tsubuzaki.djdxgo.ui.iidx.rememberSetting
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.LineWeight
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import kotlinx.coroutines.launch
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.ui.theme.Palette
import java.net.URLEncoder

internal val scoreGradientBrush = Brush.horizontalGradient(listOf(Palette.cyan, Palette.blue))

internal fun youTubeSearchURL(query: String): String =
    "https://www.youtube.com/results?search_query=" + URLEncoder.encode(query, "UTF-8")

internal data class SortOption(val key: String, val label: String)

@Composable
internal fun ScoreDataHeader(actions: @Composable RowScope.() -> Unit = {}) {
    SectionHeader(title = stringResource(R.string.games_score_data), actions = actions)
}

@Composable
internal fun ScoreLamp(color: Color) {
    Box(
        modifier = Modifier
            .width(10.dp)
            .fillMaxHeight()
            .background(color)
    )
}

@Composable
internal fun MetadataDivider() {
    MetaDivider()
}

@Composable
internal fun ScoreCountRow(count: Int) {
    CardLabel(
        text = pluralStringResource(R.plurals.games_chart_count, count, count),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(bottom = 6.dp)
    )
}

@Composable
internal fun EmptyStateCard() {
    RailCard(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text(
                text = stringResource(R.string.games_empty_title),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = stringResource(R.string.games_empty_message),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }
}

@OptIn(
    ExperimentalMaterial3Api::class,
    androidx.compose.material3.ExperimentalMaterial3ExpressiveApi::class
)
@Composable
internal fun <T> ScoresToolbar(
    query: String,
    onQueryChange: (String) -> Unit,
    searchResults: List<T>,
    searchResultContent: @Composable (T) -> Unit,
    sortOptions: List<SortOption>,
    sortMode: String,
    sortDescending: Boolean,
    onSortChange: (String, Boolean) -> Unit,
    onFilterClick: () -> Unit,
    modifier: Modifier = Modifier,
    onShareClick: (() -> Unit)? = null,
    leadingContent: (@Composable () -> Unit)? = null
) {
    var showSortMenu by remember { mutableStateOf(false) }
    var showSearchSheet by remember { mutableStateOf(false) }

    androidx.compose.material3.HorizontalFloatingToolbar(
        expanded = true,
        colors = androidx.compose.material3.FloatingToolbarDefaults
            .vibrantFloatingToolbarColors(),
        modifier = modifier
    ) {
        leadingContent?.invoke()
        if (query.isNotEmpty()) {
            FilledIconButton(onClick = { showSearchSheet = true }) {
                Icon(
                    Icons.Outlined.Search,
                    contentDescription = stringResource(R.string.games_search_hint)
                )
            }
        } else {
            IconButton(onClick = { showSearchSheet = true }) {
                Icon(
                    Icons.Outlined.Search,
                    contentDescription = stringResource(R.string.games_search_hint)
                )
            }
        }
        Box {
            IconButton(onClick = { showSortMenu = true }) {
                Icon(
                    Icons.AutoMirrored.Outlined.Sort,
                    contentDescription = stringResource(R.string.games_sort)
                )
            }
            DropdownMenu(
                expanded = showSortMenu,
                onDismissRequest = { showSortMenu = false }
            ) {
                sortOptions.forEach { option ->
                    val selected = option.key == sortMode
                    DropdownMenuItem(
                        text = { Text(option.label) },
                        leadingIcon = {
                            if (selected) {
                                Icon(Icons.Outlined.Check, contentDescription = null)
                            }
                        },
                        trailingIcon = {
                            if (selected) {
                                Icon(
                                    if (sortDescending) {
                                        Icons.Outlined.ArrowDownward
                                    } else {
                                        Icons.Outlined.ArrowUpward
                                    },
                                    contentDescription = null
                                )
                            }
                        },
                        onClick = {
                            if (selected) {
                                onSortChange(option.key, !sortDescending)
                            } else {
                                onSortChange(option.key, sortDescending)
                            }
                        }
                    )
                }
            }
        }
        IconButton(onClick = onFilterClick) {
            Icon(
                Icons.Outlined.Tune,
                contentDescription = stringResource(R.string.games_filter)
            )
        }
        if (onShareClick != null) {
            IconButton(onClick = onShareClick) {
                Icon(
                    Icons.Outlined.Share,
                    contentDescription = stringResource(R.string.share_card_title)
                )
            }
        }
    }

    if (showSearchSheet) {
        SearchSheet(
            query = query,
            onQueryChange = onQueryChange,
            results = searchResults,
            resultContent = searchResultContent,
            onDismiss = { showSearchSheet = false }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun <T> SearchSheet(
    query: String,
    onQueryChange: (String) -> Unit,
    results: List<T>,
    resultContent: @Composable (T) -> Unit,
    onDismiss: () -> Unit
) {
    val focusRequester = remember { androidx.compose.ui.focus.FocusRequester() }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(
            skipPartiallyExpanded = true
        )
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.92f)
        ) {
            OutlinedTextField(
                value = query,
                onValueChange = onQueryChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .focusRequester(focusRequester),
                placeholder = { Text(stringResource(R.string.games_search_hint)) },
                leadingIcon = { Icon(Icons.Outlined.Search, contentDescription = null) },
                trailingIcon = {
                    if (query.isNotEmpty()) {
                        IconButton(onClick = { onQueryChange("") }) {
                            Icon(
                                Icons.Outlined.Close,
                                contentDescription = stringResource(R.string.games_clear_search)
                            )
                        }
                    }
                },
                singleLine = true,
                shape = MaterialTheme.shapes.extraLarge
            )
            if (query.isNotEmpty() && results.isEmpty()) {
                Text(
                    text = stringResource(R.string.games_search_no_results),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(16.dp)
                )
            } else if (query.isNotEmpty()) {
                Box(modifier = Modifier.padding(top = 8.dp)) {
                    ScoreCountRow(count = results.size)
                }
            }
            androidx.compose.foundation.lazy.LazyColumn(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .padding(top = 8.dp)
            ) {
                items(results.size) { index ->
                    resultContent(results[index])
                    HorizontalDivider()
                }
            }
        }
    }
    LaunchedEffect(Unit) {
        focusRequester.requestFocus()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FilterSheet(
    onDismiss: () -> Unit,
    onReset: () -> Unit,
    content: @Composable ColumnScope.() -> Unit
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.scores_customize_display),
                    style = MaterialTheme.typography.titleLarge,
                    modifier = Modifier.weight(1f)
                )
                TextButton(onClick = onReset) {
                    Text(stringResource(R.string.games_filter_reset))
                }
            }
            content()
        }
    }
}

@Composable
internal fun SheetSectionHeader(title: String) {
    SectionHeader(title = title, inset = 0.dp)
}

@Composable
internal fun FilterChipGroup(
    title: String,
    options: List<Pair<String, String>>,
    selected: Set<String>,
    onToggle: (String) -> Unit,
    chipColor: ((String) -> Color)? = null,
    label: (@Composable (String, String) -> Unit)? = null
) {
    ChipGroup(title = title) {
        options.forEach { (value, text) ->
            BadgeFilterChip(
                isOn = value in selected,
                isDimmed = selected.isNotEmpty() && value !in selected,
                onClick = { onToggle(value) }
            ) {
                if (label != null) {
                    label(value, text)
                } else {
                    Text(
                        text = text,
                        style = playline(13.sp, if (chipColor != null) LineWeight.regular else LineWeight.heavy),
                        color = chipColor?.invoke(value) ?: Color.White,
                        maxLines = 1
                    )
                }
            }
        }
    }
}

@Composable
internal fun LevelFilterChipGroup(
    title: String,
    levels: List<String>,
    selected: Set<String>,
    onToggle: (String) -> Unit
) {
    ChipGroup(title = title) {
        levels.forEach { level ->
            BadgeFilterChip(
                isOn = level in selected,
                isDimmed = selected.isNotEmpty() && level !in selected,
                onClick = { onToggle(level) }
            ) {
                LevelNumber(level = level, size = 16.dp)
            }
        }
    }
}

@Composable
internal fun DifficultyFilterChipGroup(
    title: String,
    options: List<Pair<String, String>>,
    selected: Set<String>,
    onToggle: (String) -> Unit,
    tint: (String) -> Color
) {
    ChipGroup(title = title) {
        options.forEach { (value, text) ->
            val color = tint(value)
            BadgeFilterChip(
                isOn = value in selected,
                isDimmed = selected.isNotEmpty() && value !in selected,
                fill = color,
                onClick = { onToggle(value) }
            ) {
                OutlinedText(
                    text = text,
                    style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Black),
                    fill = Color.White,
                    outline = androidx.compose.ui.graphics.lerp(color, Color.Black, 0.55f),
                    outlineWidth = 0.55.dp
                )
            }
        }
    }
}

internal class ToggleChip(val label: String, val isOn: Boolean, val onClick: () -> Unit)

@Composable
internal fun ToggleChipGroup(title: String, chips: List<ToggleChip>) {
    ChipGroup(title = title) {
        chips.forEach { chip -> TextFilterChip(text = chip.label, isOn = chip.isOn, onClick = chip.onClick) }
    }
}

@Composable
internal fun SectionVisibilityChips(
    showsLastPlay: Boolean = true,
    showsPerLevel: Boolean = false,
    showsGoals: Boolean = true,
    suggestions: List<Pair<String, String>> = emptyList()
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val overview by rememberSetting(SettingsKeys.sectionOverviewVisible, true)
    val lastPlay by rememberSetting(SettingsKeys.sectionLastPlayVisible, true)
    val perLevel by rememberSetting(SettingsKeys.sectionPerLevelVisible, true)
    val goals by rememberSetting(SettingsKeys.sectionGoalsVisible, true)
    val scoreData by rememberSetting(SettingsKeys.sectionScoreDataVisible, true)
    val hidden = rememberHiddenSuggestionCards()
    fun toggle(key: Preferences.Key<Boolean>, current: Boolean) {
        scope.launch { context.setSetting(key, !current) }
    }
    ToggleChipGroup(
        title = stringResource(R.string.scores_display_sections),
        chips = buildList {
            add(ToggleChip(stringResource(R.string.analytics_section_overview), overview) {
                toggle(SettingsKeys.sectionOverviewVisible, overview)
            })
            if (showsLastPlay) {
                add(ToggleChip(stringResource(R.string.analytics_section_last_play), lastPlay) {
                    toggle(SettingsKeys.sectionLastPlayVisible, lastPlay)
                })
            }
            if (showsPerLevel) {
                add(ToggleChip(stringResource(R.string.analytics_section_per_level), perLevel) {
                    toggle(SettingsKeys.sectionPerLevelVisible, perLevel)
                })
            }
            if (showsGoals) {
                add(ToggleChip(stringResource(R.string.goals_title), goals) {
                    toggle(SettingsKeys.sectionGoalsVisible, goals)
                })
            }
            suggestions.forEach { (id, title) ->
                add(ToggleChip(title, id !in hidden) {
                    scope.launch {
                        context.setSetting(
                            SettingsKeys.suggestionHiddenCards,
                            if (id in hidden) hidden - id else hidden + id
                        )
                    }
                })
            }
            add(ToggleChip(stringResource(R.string.games_score_data), scoreData) {
                toggle(SettingsKeys.sectionScoreDataVisible, scoreData)
            })
        }
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ViewerScaffold(
    onBack: () -> Unit,
    content: @Composable (PaddingValues) -> Unit
) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = {},
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.games_back)
                        )
                    }
                }
            )
        },
        content = content
    )
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
internal fun ViewerWithSelector(
    onBack: () -> Unit,
    selector: (@Composable () -> Unit)?,
    topBarActions: @Composable RowScope.() -> Unit = {},
    content: @Composable ColumnScope.() -> Unit
) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = {},
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.games_back)
                        )
                    }
                },
                actions = topBarActions
            )
        }
    ) { padding ->
        val density = LocalDensity.current
        val focusManager = LocalFocusManager.current
        val dismissKeyboardOnScroll = remember(focusManager) {
            object : NestedScrollConnection {
                override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                    if (source == NestedScrollSource.UserInput && available.y != 0f) {
                        focusManager.clearFocus()
                    }
                    return Offset.Zero
                }
            }
        }
        var selectorHeight by remember { mutableStateOf(0.dp) }
        val isKeyboardVisible = WindowInsets.isImeVisible
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .nestedScroll(dismissKeyboardOnScroll)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = if (selector != null && !isKeyboardVisible) selectorHeight + 24.dp else 24.dp)
                    .imePadding(),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                content = content
            )
            if (selector != null && !isKeyboardVisible) {
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .onSizeChanged { selectorHeight = with(density) { it.height.toDp() } }
                        .navigationBarsPadding()
                        .padding(horizontal = 20.dp, vertical = 12.dp)
                ) {
                    selector()
                }
            }
        }
    }
}

@Composable
internal fun ViewerTitle(title: String) {
    Text(
        text = title,
        style = MaterialTheme.typography.headlineSmall.gameFont(GameFontWidth.COMPRESSED),
        fontWeight = FontWeight.Black,
        textAlign = TextAlign.Center,
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp)
    )
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun <T> ExpressiveLevelSelector(
    items: List<T>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    label: @Composable (T) -> Unit
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        items.forEachIndexed { index, item ->
            androidx.compose.material3.ToggleButton(
                checked = index == selectedIndex,
                onCheckedChange = { onSelect(index) },
                modifier = Modifier
                    .weight(1f)
                    .semantics { role = Role.RadioButton },
                contentPadding = androidx.compose.foundation.layout.PaddingValues(vertical = 12.dp)
            ) {
                label(item)
            }
        }
    }
}

@Composable
internal fun DetailCard(
    modifier: Modifier = Modifier,
    railColor: Color? = null,
    railBrush: Brush? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    RailCard(modifier = modifier.fillMaxWidth(), railColor = railColor, railBrush = railBrush) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            content = content
        )
    }
}

@Composable
internal fun DetailRow(
    label: String,
    value: String,
    color: Color = Color.Unspecified,
    brush: Brush? = null,
    valueStyle: TextStyle? = null,
    outline: Color? = null
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        CardLabel(label)
        Spacer(modifier = Modifier.weight(1f))
        val style = valueStyle ?: scoreline(LineSize.callout)
        if (brush != null && outline != null) {
            OutlinedText(text = value, style = style, fill = brush, outline = outline, outlineWidth = 0.3.dp)
        } else if (brush != null) {
            Text(text = value, style = style.merge(TextStyle(brush = brush)))
        } else {
            Text(text = value, style = style, color = color)
        }
    }
}

@Composable
internal fun RowScope.CountCell(label: String, value: String, color: Color) {
    Column(
        modifier = Modifier.weight(1f),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        CardLabel(label)
        Text(text = value, style = scoreline(LineSize.callout), color = color)
    }
}

@Composable
internal fun RowScope.ChartActionButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    TextButton(
        onClick = onClick,
        modifier = Modifier.weight(1f)
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.padding(vertical = 8.dp)
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                modifier = Modifier.size(26.dp),
                tint = LocalContentColor.current
            )
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center
            )
        }
    }
}

@Composable
internal fun SelectorLabel(level: String, name: String, color: Color) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        LevelNumber(level = level, size = 18.dp, tint = color, isColored = true)
        Text(
            text = name,
            style = TextStyle(fontSize = 9.sp, fontWeight = FontWeight.Black),
            color = color,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}
