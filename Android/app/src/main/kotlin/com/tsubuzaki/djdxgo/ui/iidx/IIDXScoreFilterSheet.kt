package com.tsubuzaki.djdxgo.ui.iidx

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.iidx.IIDXClearType
import com.tsubuzaki.djdxgo.data.iidx.IIDXDJLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXLevel
import com.tsubuzaki.djdxgo.data.iidx.IIDXVersion
import com.tsubuzaki.djdxgo.data.setSetting
import com.tsubuzaki.djdxgo.ui.analytics.SuggestionCards
import com.tsubuzaki.djdxgo.ui.common.IIDXClearTypeText
import com.tsubuzaki.djdxgo.ui.common.IIDXDJLevelText
import com.tsubuzaki.djdxgo.ui.games.DifficultyFilterChipGroup
import com.tsubuzaki.djdxgo.ui.games.FilterChipGroup
import com.tsubuzaki.djdxgo.ui.games.FilterSheet
import com.tsubuzaki.djdxgo.ui.games.LevelFilterChipGroup
import com.tsubuzaki.djdxgo.ui.games.SectionVisibilityChips
import com.tsubuzaki.djdxgo.ui.games.SheetSectionHeader
import com.tsubuzaki.djdxgo.ui.games.ToggleChip
import com.tsubuzaki.djdxgo.ui.games.ToggleChipGroup
import com.tsubuzaki.djdxgo.ui.theme.IIDXColors
import com.tsubuzaki.djdxgo.ui.theme.playline
import kotlinx.coroutines.launch

@Composable
fun IIDXScoreFilterSheet(onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val levelFilters by rememberSetting(SettingsKeys.iidxLevelFilters, emptySet())
    val difficultyFilters by rememberSetting(SettingsKeys.iidxDifficultyFilters, emptySet())
    val clearTypeFilters by rememberSetting(SettingsKeys.iidxClearTypeFilters, emptySet())
    val djLevelFilters by rememberSetting(SettingsKeys.iidxDJLevelFilters, emptySet())
    val versionFilters by rememberSetting(SettingsKeys.iidxVersionFilters, emptySet())
    val scoreAvailableOnly by rememberSetting(SettingsKeys.iidxScoreAvailableOnly, true)
    val beginnerHidden by rememberSetting(SettingsKeys.iidxBeginnerLevelHidden, true)
    val genreVisible by rememberSetting(SettingsKeys.iidxGenreVisible, false)
    val artistVisible by rememberSetting(SettingsKeys.iidxArtistVisible, true)
    val levelVisible by rememberSetting(SettingsKeys.iidxLevelVisible, true)
    val djLevelVisible by rememberSetting(SettingsKeys.iidxDJLevelVisible, true)
    val scoreRateVisible by rememberSetting(SettingsKeys.iidxScoreRateVisible, true)
    val scoreVisible by rememberSetting(SettingsKeys.iidxScoreVisible, true)
    val lastPlayDateVisible by rememberSetting(SettingsKeys.iidxLastPlayDateVisible, false)

    fun <T> set(key: Preferences.Key<T>, value: T) {
        scope.launch { context.setSetting(key, value) }
    }

    fun toggle(key: Preferences.Key<Set<String>>, current: Set<String>, value: String) {
        set(key, if (value in current) current - value else current + value)
    }

    fun flag(label: String, key: Preferences.Key<Boolean>, current: Boolean) =
        ToggleChip(label, current) { set(key, !current) }

    FilterSheet(
        onDismiss = onDismiss,
        onReset = {
            set(SettingsKeys.iidxLevelFilters, emptySet())
            set(SettingsKeys.iidxDifficultyFilters, emptySet())
            set(SettingsKeys.iidxClearTypeFilters, emptySet())
            set(SettingsKeys.iidxDJLevelFilters, emptySet())
            set(SettingsKeys.iidxVersionFilters, emptySet())
        }
    ) {
        SheetSectionHeader(stringResource(R.string.games_filter))
        DifficultyFilterChipGroup(
            title = stringResource(R.string.scores_filter_level),
            options = IIDXLevel.entries
                .filter { !beginnerHidden || it != IIDXLevel.BEGINNER }
                .map { it.code to it.name },
            selected = levelFilters,
            onToggle = { toggle(SettingsKeys.iidxLevelFilters, levelFilters, it) },
            tint = { code -> IIDXLevel.fromCode(code)?.let(IIDXColors::levelColor) ?: Color.Gray }
        )
        LevelFilterChipGroup(
            title = stringResource(R.string.scores_filter_difficulty),
            levels = (1..12).map { it.toString() },
            selected = difficultyFilters,
            onToggle = { toggle(SettingsKeys.iidxDifficultyFilters, difficultyFilters, it) }
        )
        FilterChipGroup(
            title = stringResource(R.string.scores_filter_clear_type),
            options = IIDXClearType.ascending.reversed().map { it.value to it.value },
            selected = clearTypeFilters,
            onToggle = { toggle(SettingsKeys.iidxClearTypeFilters, clearTypeFilters, it) },
            label = { value, _ -> IIDXClearTypeText(value, playline(13.sp)) }
        )
        FilterChipGroup(
            title = stringResource(R.string.scores_filter_dj_level),
            options = IIDXDJLevel.sorted.reversed().map { it.value to it.value },
            selected = djLevelFilters,
            onToggle = { toggle(SettingsKeys.iidxDJLevelFilters, djLevelFilters, it) },
            label = { value, _ -> IIDXDJLevelText(value, playline(15.sp)) }
        )
        FilterChipGroup(
            title = stringResource(R.string.scores_filter_version),
            options = IIDXVersion.entries.reversed().map { it.marketingName to it.marketingName },
            selected = versionFilters,
            onToggle = { toggle(SettingsKeys.iidxVersionFilters, versionFilters, it) },
            label = { value, text ->
                Text(
                    text = text,
                    style = playline(12.sp),
                    color = IIDXColors.versionColor(value, true) ?: Color.White,
                    maxLines = 1
                )
            }
        )
        SheetSectionHeader(stringResource(R.string.scores_display_header))
        ToggleChipGroup(
            title = stringResource(R.string.games_filter),
            chips = listOf(
                flag(
                    stringResource(R.string.scores_filter_score_only),
                    SettingsKeys.iidxScoreAvailableOnly, scoreAvailableOnly
                ),
                flag(
                    stringResource(R.string.scores_filter_hide_beginner),
                    SettingsKeys.iidxBeginnerLevelHidden, beginnerHidden
                )
            )
        )
        ToggleChipGroup(
            title = stringResource(R.string.scores_display_fields),
            chips = listOf(
                flag(stringResource(R.string.scores_display_genre), SettingsKeys.iidxGenreVisible, genreVisible),
                flag(stringResource(R.string.scores_display_artist), SettingsKeys.iidxArtistVisible, artistVisible),
                flag(stringResource(R.string.scores_display_level), SettingsKeys.iidxLevelVisible, levelVisible),
                flag(
                    stringResource(R.string.scores_display_dj_level),
                    SettingsKeys.iidxDJLevelVisible, djLevelVisible
                ),
                flag(
                    stringResource(R.string.scores_display_score_rate),
                    SettingsKeys.iidxScoreRateVisible, scoreRateVisible
                ),
                flag(stringResource(R.string.scores_display_score), SettingsKeys.iidxScoreVisible, scoreVisible),
                flag(
                    stringResource(R.string.scores_display_last_play_date),
                    SettingsKeys.iidxLastPlayDateVisible, lastPlayDateVisible
                )
            )
        )
        SectionVisibilityChips(
            showsPerLevel = true,
            suggestions = buildList {
                add(SuggestionCards.IIDX_DJ_LEVEL to stringResource(R.string.analytics_suggestions_next_dj_level))
                SuggestionCards.iidxClearLampCards.forEach { (id, target) ->
                    add(id to stringResource(R.string.analytics_suggestions_next_clear_lamp_target, target.value))
                }
                add(
                    SuggestionCards.IIDX_NOT_PLAYED_RECENTLY to
                        stringResource(R.string.analytics_suggestions_not_played_recently)
                )
            }
        )
    }
}
