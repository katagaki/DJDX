package com.tsubuzaki.djdxgo.ui.analytics

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.CountTile
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import com.tsubuzaki.djdxgo.data.optionalSettingFlow
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.data.settingsDataStore
import kotlinx.coroutines.launch

class CardLayoutController(
    val order: List<String>,
    val visible: Set<String>,
    val collapsed: Set<String>,
    private val onOrderChange: (List<String>) -> Unit,
    private val onVisibleChange: (Set<String>) -> Unit,
    private val onCollapsedChange: (Set<String>) -> Unit
) {
    fun isVisible(id: String): Boolean = id in visible

    fun isExpanded(section: String, isEditing: Boolean): Boolean = isEditing || section !in collapsed

    fun shown(ids: List<String>, isEditing: Boolean): List<String> =
        order.filter { it in ids && (isEditing || it in visible) }

    fun toggleVisible(id: String) {
        onVisibleChange(if (id in visible) visible - id else visible + id)
    }

    fun toggleSection(section: String) {
        onCollapsedChange(if (section in collapsed) collapsed - section else collapsed + section)
    }

    fun canMove(id: String, delta: Int, sameSection: (String) -> Boolean): Boolean =
        neighbor(id, delta, sameSection) != null

    fun move(id: String, delta: Int, sameSection: (String) -> Boolean) {
        val target = neighbor(id, delta, sameSection) ?: return
        val reordered = order.toMutableList()
        val from = reordered.indexOf(id)
        val to = reordered.indexOf(target)
        reordered[from] = target
        reordered[to] = id
        onOrderChange(reordered)
    }

    private fun neighbor(id: String, delta: Int, sameSection: (String) -> Boolean): String? {
        val sectionIDs = order.filter(sameSection)
        val index = sectionIDs.indexOf(id)
        if (index < 0) return null
        return sectionIDs.getOrNull(index + delta)
    }
}

private fun insertingMissing(order: List<String>, defaultOrder: List<String>): List<String> {
    val result = order.toMutableList()
    defaultOrder.forEachIndexed { index, id ->
        if (id in result) return@forEachIndexed
        val predecessor = if (index > 0) result.indexOf(defaultOrder[index - 1]) else -1
        if (predecessor >= 0) result.add(predecessor + 1, id) else result.add(id)
    }
    return result
}

@Composable
fun rememberCardLayout(
    orderKey: Preferences.Key<String>,
    visibleKey: Preferences.Key<Set<String>>,
    collapsedKey: Preferences.Key<Set<String>>,
    defaultOrder: List<String>,
    defaultVisible: Set<String>
): CardLayoutController {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val storedOrder by remember(orderKey) { context.optionalSettingFlow(orderKey) }
        .collectAsState(initial = null)
    val storedVisible by remember(visibleKey) { context.optionalSettingFlow(visibleKey) }
        .collectAsState(initial = null)
    val storedCollapsed by remember(collapsedKey) { context.optionalSettingFlow(collapsedKey) }
        .collectAsState(initial = null)
    LaunchedEffect(orderKey, visibleKey) {
        context.settingsDataStore.edit { preferences ->
            val stored = preferences[orderKey]?.split(",")
                ?.filter { it in defaultOrder }
                ?.distinct()
                ?.takeIf { it.isNotEmpty() } ?: return@edit
            val added = defaultOrder.filter { it !in stored }
            if (added.isEmpty()) return@edit
            preferences[orderKey] = insertingMissing(stored, defaultOrder).joinToString(",")
            val addedVisible = added.filter { it in defaultVisible }
            if (addedVisible.isNotEmpty()) {
                preferences[visibleKey] = (preferences[visibleKey] ?: defaultVisible) + addedVisible
            }
        }
    }
    val order = storedOrder
        ?.split(",")
        ?.filter { it in defaultOrder }
        ?.distinct()
        ?.let { decoded -> insertingMissing(decoded, defaultOrder) }
        ?.takeIf { it.isNotEmpty() }
        ?: defaultOrder
    return CardLayoutController(
        order = order,
        visible = storedVisible ?: defaultVisible,
        collapsed = storedCollapsed.orEmpty(),
        onOrderChange = { scope.launch { context.setSetting(orderKey, it.joinToString(",")) } },
        onVisibleChange = { scope.launch { context.setSetting(visibleKey, it) } },
        onCollapsedChange = { scope.launch { context.setSetting(collapsedKey, it) } }
    )
}

@Composable
internal fun AnalyticsSectionHeader(
    title: String,
    isCollapsible: Boolean,
    isExpanded: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {}
) {
    SectionHeader(
        title = title,
        modifier = modifier,
        isCollapsible = isCollapsible,
        isExpanded = isExpanded,
        onToggle = onToggle,
        actions = actions
    )
}

@Composable
internal fun EditableCard(
    isEditing: Boolean,
    isVisible: Boolean,
    onToggle: () -> Unit,
    canMoveBackward: Boolean,
    canMoveForward: Boolean,
    onMoveBackward: () -> Unit,
    onMoveForward: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    Box(modifier = modifier) {
        Box(modifier = Modifier.alpha(if (isEditing && !isVisible) 0.4f else 1f)) {
            content()
        }
        if (isEditing) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    
                    .clickable(onClick = onToggle)
            )
            if (!isVisible) {
                Icon(
                    imageVector = Icons.Default.VisibilityOff,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier
                        .align(Alignment.Center)
                        .size(28.dp)
                )
            }
            Row(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                MoveButton(Icons.AutoMirrored.Filled.KeyboardArrowLeft, canMoveBackward, onMoveBackward)
                MoveButton(Icons.AutoMirrored.Filled.KeyboardArrowRight, canMoveForward, onMoveForward)
            }
        }
    }
}

@Composable
private fun MoveButton(icon: ImageVector, enabled: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(26.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.secondaryContainer.copy(alpha = if (enabled) 1f else 0.4f))
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSecondaryContainer.copy(alpha = if (enabled) 1f else 0.4f),
            modifier = Modifier.size(18.dp)
        )
    }
}

@Composable
internal fun OverviewCard(
    caption: String,
    modifier: Modifier = Modifier,
    contentHeight: Dp = 52.dp,
    onClick: (() -> Unit)?,
    content: @Composable ColumnScope.() -> Unit
) {
    RailCard(modifier = modifier.fillMaxWidth(), onClick = onClick) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(DesignMetrics.cardPadding),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            CardLabel(caption)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(contentHeight),
                content = content
            )
        }
    }
}

@Composable
internal fun CountCard(
    count: Int,
    title: String,
    railColor: Color?,
    modifier: Modifier = Modifier,
    railBrush: Brush? = null,
    titleContent: (@Composable () -> Unit)? = null,
    onClick: (() -> Unit)?
) {
    CountTile(
        count = count,
        title = title,
        railColor = railColor,
        railBrush = railBrush,
        modifier = modifier,
        onClick = onClick,
        titleContent = titleContent
    )
}
