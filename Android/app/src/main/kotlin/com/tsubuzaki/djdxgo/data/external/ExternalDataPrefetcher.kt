package com.tsubuzaki.djdxgo.data.external

import android.content.Context
import androidx.datastore.preferences.core.Preferences
import com.tsubuzaki.djdxgo.data.SettingsKeys
import com.tsubuzaki.djdxgo.data.setSetting
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface ExternalDataPrefetchStatus {
    data object Idle : ExternalDataPrefetchStatus
    data class Downloading(val progress: Float) : ExternalDataPrefetchStatus
    data class Completed(val count: Int) : ExternalDataPrefetchStatus
    data object Failed : ExternalDataPrefetchStatus
}

class ExternalDataPrefetcher(
    private val context: Context,
    private val reloader: ExternalDataReloader,
    private val onDataChanged: () -> Unit
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val jobs = mutableMapOf<ExternalDataSource, Job>()

    private val statusesState = MutableStateFlow<Map<ExternalDataSource, ExternalDataPrefetchStatus>>(emptyMap())
    val statuses: StateFlow<Map<ExternalDataSource, ExternalDataPrefetchStatus>> = statusesState.asStateFlow()

    fun startIfNeeded() {
        for (source in orderedSources) {
            val current = statusesState.value[source]
            if (current is ExternalDataPrefetchStatus.Downloading || current is ExternalDataPrefetchStatus.Completed) {
                continue
            }
            jobs[source]?.cancel()
            jobs[source] = scope.launch {
                val existing = reloader.entryCount(source)
                if (existing > 0) {
                    context.setSetting(settingKey(source), true)
                    setStatus(source, ExternalDataPrefetchStatus.Completed(existing))
                    return@launch
                }
                download(source)
            }
        }
    }

    fun retry(source: ExternalDataSource) {
        if (statusesState.value[source] is ExternalDataPrefetchStatus.Downloading) return
        jobs[source]?.cancel()
        jobs[source] = scope.launch {
            download(source)
        }
    }

    private suspend fun download(source: ExternalDataSource) {
        setStatus(source, ExternalDataPrefetchStatus.Downloading(0f))
        val result = reloader.reload(source) { progress ->
            setStatus(source, ExternalDataPrefetchStatus.Downloading(progress))
        }
        val count = result.getOrNull() ?: 0
        if (result.isSuccess && count > 0) {
            context.setSetting(settingKey(source), true)
            onDataChanged()
            setStatus(source, ExternalDataPrefetchStatus.Completed(count))
        } else {
            setStatus(source, ExternalDataPrefetchStatus.Failed)
        }
    }

    private fun setStatus(source: ExternalDataSource, status: ExternalDataPrefetchStatus) {
        statusesState.update { it + (source to status) }
    }

    private fun settingKey(source: ExternalDataSource): Preferences.Key<Boolean> = when (source) {
        ExternalDataSource.TEXTAGE -> SettingsKeys.externalTextageEnabled
        ExternalDataSource.TEXTAGE_CHART_VIEWER -> SettingsKeys.externalTextageChartViewerEnabled
        ExternalDataSource.SDVX_IN -> SettingsKeys.externalSDVXInEnabled
        ExternalDataSource.WIKI_IIDX -> SettingsKeys.externalBemaniWikiEnabled
        ExternalDataSource.BM2DX -> SettingsKeys.externalBM2DXEnabled
        ExternalDataSource.WIKI_DDR -> SettingsKeys.externalDDREnabled
    }

    companion object {
        val orderedSources = listOf(
            ExternalDataSource.TEXTAGE_CHART_VIEWER,
            ExternalDataSource.TEXTAGE,
            ExternalDataSource.SDVX_IN,
            ExternalDataSource.WIKI_IIDX,
            ExternalDataSource.WIKI_DDR,
            ExternalDataSource.BM2DX
        )
    }
}
