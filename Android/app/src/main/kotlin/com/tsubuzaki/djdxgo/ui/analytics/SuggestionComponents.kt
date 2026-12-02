package com.tsubuzaki.djdxgo.ui.analytics

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.optionalSettingFlow
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.MetaDivider
import com.tsubuzaki.djdxgo.ui.common.SectionHeader
import com.tsubuzaki.djdxgo.ui.iidx.rememberSetting
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import kotlinx.coroutines.launch

object SuggestionCards {
    const val IIDX_DJ_LEVEL = "iidxDJLevel"
    const val IIDX_NOT_PLAYED_RECENTLY = "iidxNotPlayedRecently"
    const val SDVX_VOLFORCE = "sdvxVolforce"
    const val DDR_FLARE_SKILL = "ddrFlareSkill"
    const val SECTION_LIMIT = 20

    val iidxClearLampCards: List<Pair<String, IIDXClearType>> = listOf(
        "iidxAlmostFullCombo" to IIDXClearType.FULL_COMBO_CLEAR,
        "iidxAlmostExHard" to IIDXClearType.EX_HARD_CLEAR,
        "iidxAlmostHard" to IIDXClearType.HARD_CLEAR,
        "iidxAlmostClear" to IIDXClearType.CLEAR,
        "iidxAlmostEasy" to IIDXClearType.EASY_CLEAR,
        "iidxAlmostAssist" to IIDXClearType.ASSIST_CLEAR
    )

    val defaultHidden: Set<String> = setOf(
        "iidxAlmostFullCombo", "iidxAlmostExHard", "iidxAlmostClear", "iidxAlmostEasy", "iidxAlmostAssist"
    )
}

internal class SuggestionSectionSpec(
    val id: String,
    val title: String,
    val canShare: Boolean = false,
    val onShare: () -> Unit = {},
    val content: @Composable () -> Unit
)

@Composable
fun rememberHiddenSuggestionCards(): Set<String> {
    val context = LocalContext.current
    val stored by remember { context.optionalSettingFlow(SettingsKeys.suggestionHiddenCards) }
        .collectAsState(initial = null)
    return stored ?: SuggestionCards.defaultHidden
}

@Composable
internal fun SuggestionSections(sections: List<SuggestionSectionSpec>) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val hidden = rememberHiddenSuggestionCards()
    val collapsed by rememberSetting(SettingsKeys.suggestionCollapsedCards, emptySet())
    val shown = sections.filter { it.id !in hidden }
    if (shown.isEmpty()) return
    Column(
        modifier = Modifier.padding(top = DesignMetrics.sectionGap),
        verticalArrangement = Arrangement.spacedBy(DesignMetrics.sectionGap)
    ) {
        shown.forEach { section ->
            val isExpanded = section.id !in collapsed
            Column {
                SectionHeader(
                    title = section.title,
                    isCollapsible = true,
                    isExpanded = isExpanded,
                    onToggle = {
                        scope.launch {
                            context.setSetting(
                                SettingsKeys.suggestionCollapsedCards,
                                if (isExpanded) collapsed + section.id else collapsed - section.id
                            )
                        }
                    },
                    actions = {
                        if (section.canShare) {
                            IconButton(
                                onClick = section.onShare,
                                modifier = Modifier.size(DesignMetrics.sectionHeaderIconSize)
                            ) {
                                Icon(
                                    Icons.Outlined.Share,
                                    contentDescription = stringResource(R.string.share_card_title),
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                    }
                )
                if (isExpanded) {
                    Box(modifier = Modifier.padding(top = 8.dp)) { section.content() }
                }
            }
        }
    }
}

@Composable
internal fun <T> SuggestionRows(
    items: List<T>,
    limit: Int = SuggestionCards.SECTION_LIMIT,
    row: @Composable (T) -> Unit
) {
    Column(modifier = Modifier.fillMaxWidth()) {
        HorizontalDivider()
        if (items.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .defaultMinSize(minHeight = DesignMetrics.emptyCardHeight),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.analytics_suggestions_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            HorizontalDivider()
        } else {
            items.take(limit).forEach { item ->
                row(item)
                HorizontalDivider()
            }
        }
    }
}

@Composable
internal fun RowScope.SuggestionTarget(gain: String, isInline: Boolean = true, target: @Composable () -> Unit) {
    if (isInline) MetaDivider()
    target()
    Text(text = gain, style = scoreline(LineSize.caption), color = Palette.orange, maxLines = 1)
}
