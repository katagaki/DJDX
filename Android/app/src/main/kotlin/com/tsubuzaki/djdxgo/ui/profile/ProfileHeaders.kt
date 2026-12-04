package com.tsubuzaki.djdxgo.ui.profile

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tsubuzaki.djdxgo.AppContainer
import androidx.compose.foundation.layout.width
import com.tsubuzaki.djdxgo.R
import com.tsubuzaki.djdxgo.ui.common.CardLabel
import com.tsubuzaki.djdxgo.ui.common.DesignMetrics
import com.tsubuzaki.djdxgo.ui.common.RailCard
import com.tsubuzaki.djdxgo.ui.theme.LineSize
import com.tsubuzaki.djdxgo.ui.theme.playline
import com.tsubuzaki.djdxgo.ui.theme.scoreline
import com.tsubuzaki.djdxgo.data.ddr.DDRPlayStyle
import com.tsubuzaki.djdxgo.data.iidx.IIDXPlayType
import com.tsubuzaki.djdxgo.ui.common.RadarChart
import com.tsubuzaki.djdxgo.ui.common.RadarValuesList
import com.tsubuzaki.djdxgo.ui.theme.Palette
import com.tsubuzaki.djdxgo.ui.theme.RadarColors

@Composable
fun IIDXProfileHeader(container: AppContainer, playType: IIDXPlayType, modifier: Modifier = Modifier) {
    val profile by container.profileRepository.iidx.collectAsState()
    if (!profile.hasData) return
    val rank = (if (playType == IIDXPlayType.SINGLE) profile.spRank else profile.dpRank)
        ?.takeIf { it != "--" }
    val radar = if (playType == IIDXPlayType.SINGLE) profile.spRadar else profile.dpRadar
    var isShowingValues by remember { mutableStateOf(false) }
    val density = LocalDensity.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DesignMetrics.profileHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        profile.qpro?.let {
            Image(
                bitmap = it.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxHeight()
            )
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            profile.djName?.let {
                Text(text = it, style = playline(16.sp), maxLines = 1)
            }
            rank?.let {
                Text(
                    text = it,
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1
                )
            }
        }
        if (radar != null) {
            Box(
                modifier = Modifier
                    .width(132.dp)
                    .fillMaxHeight()
                    .clickable { isShowingValues = !isShowingValues },
                contentAlignment = Alignment.Center
            ) {
                if (isShowingValues) {
                    RadarValuesList(
                        data = radar,
                        fontSize = with(density) { 7.dp.toSp() },
                        lineHeight = with(density) { 8.dp.toSp() },
                        showsTotal = false
                    )
                } else {
                    RadarChart(
                        data = radar,
                        color = RadarColors.playerColor(radar),
                        labelSize = 6.5.dp,
                        lineWidth = 0.75.dp,
                        inset = 16.dp,
                        modifier = Modifier.fillMaxWidth().fillMaxHeight()
                    )
                }
            }
        }
    }
}

@Composable
fun SDVXProfileHeader(container: AppContainer, modifier: Modifier = Modifier) {
    val profile by container.profileRepository.sdvx.collectAsState()
    if (!profile.hasData) return
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DesignMetrics.profileHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        profile.apCard?.let {
            Image(
                bitmap = it.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(8.dp))
            )
        }
        Text(
            text = profile.playerName.orEmpty(),
            style = playline(16.sp),
            modifier = Modifier.weight(1f)
        )
        if (profile.volforceIcon != null || profile.volforce != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                profile.volforceIcon?.let {
                    Image(
                        bitmap = it.asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.height(48.dp)
                    )
                }
                profile.volforce?.let { Text(text = it, style = scoreline(LineSize.title3)) }
            }
        }
    }
}

@Composable
fun PolarisChordProfileHeader(container: AppContainer, modifier: Modifier = Modifier) {
    val profile by container.profileRepository.polarisChord.collectAsState()
    if (!profile.hasData) return
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DesignMetrics.profileHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            profile.playerName?.let {
                Text(text = it, style = playline(16.sp), maxLines = 1)
            }
            profile.title?.let {
                Text(
                    text = it,
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        profile.paClass?.let {
            StatBlock(stringResource(R.string.polaris_pa_class), it, profile.paClassIcon)
        }
        profile.paSkill?.let {
            StatBlock(stringResource(R.string.polaris_pa_skill), it, profile.paSkillIcon)
        }
    }
}

@Composable
fun GITADORAProfileHeader(container: AppContainer, modifier: Modifier = Modifier) {
    val profile by container.profileRepository.gitadora.collectAsState()
    if (!profile.hasData) return
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DesignMetrics.profileHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = profile.playerName.orEmpty(),
            style = playline(16.sp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        StatBlock("GF ${stringResource(R.string.gitadora_skill)}", profile.skill["gf"] ?: "0.00", null)
        StatBlock("DM ${stringResource(R.string.gitadora_skill)}", profile.skill["dm"] ?: "0.00", null)
    }
}

@Composable
fun DDRProfileHeader(container: AppContainer, modifier: Modifier = Modifier) {
    val profile by container.profileRepository.ddr.collectAsState()
    if (!profile.hasData) return
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DesignMetrics.profileHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = profile.dancerName.orEmpty(),
            style = playline(16.sp),
            maxLines = 1,
            modifier = Modifier.weight(1f)
        )
        DDRPlayStyle.entries.forEach { style ->
            RailCard(modifier = Modifier.fillMaxHeight()) {
                Column(
                    modifier = Modifier
                        .widthIn(min = 64.dp)
                        .fillMaxHeight()
                        .padding(horizontal = DesignMetrics.cardPadding, vertical = 4.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    CardLabel(style.value)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        profile.flareIcon[style]?.let {
                            Image(bitmap = it.asImageBitmap(), contentDescription = null, modifier = Modifier.height(18.dp))
                        }
                        Text(text = profile.flareSkill[style] ?: "0", style = scoreline(LineSize.callout))
                    }
                    profile.danRank[style]?.let {
                        Image(bitmap = it.asImageBitmap(), contentDescription = null, modifier = Modifier.height(16.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun StatBlock(label: String, value: String, icon: android.graphics.Bitmap?) {
    RailCard(modifier = Modifier.fillMaxHeight()) {
        Column(
            modifier = Modifier
                .widthIn(min = 64.dp)
                .fillMaxHeight()
                .padding(horizontal = DesignMetrics.cardPadding, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            CardLabel(label)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                icon?.let {
                    Image(bitmap = it.asImageBitmap(), contentDescription = null, modifier = Modifier.height(24.dp))
                }
                Text(text = value, style = scoreline(LineSize.callout))
            }
        }
    }
}

@Composable
fun DDRDataSourceWarning(onOpenDataSources: () -> Unit, modifier: Modifier = Modifier) {
    RailCard(modifier = modifier.fillMaxWidth(), railColor = Palette.orange) {
        Row(
            modifier = Modifier.padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Icon(Icons.Default.Warning, contentDescription = null, tint = Palette.orange)
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    text = stringResource(R.string.ddr_data_source_warning_title),
                    style = MaterialTheme.typography.titleSmall
                )
                Text(
                    text = stringResource(R.string.ddr_data_source_warning_message),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                Spacer(modifier = Modifier.height(2.dp))
                TextButton(
                    onClick = onOpenDataSources,
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)
                ) {
                    Text(stringResource(R.string.ddr_data_source_warning_action), color = Palette.orange)
                }
            }
        }
    }
}
