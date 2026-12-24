package com.tsubuzaki.djdxgo.ui

import android.net.Uri
import com.tsubuzaki.djdxgo.data.Game
import com.tsubuzaki.djdxgo.data.sessions.CapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.SDVXCapturedPlay
import com.tsubuzaki.djdxgo.data.sessions.SessionPlay
import com.tsubuzaki.djdxgo.data.external.SDVXInChart

object Routes {
    const val SCORES = "scores"
    const val IMPORT = "import"
    const val EXTERNAL_DATA = "externalData"
    const val ATTRIBUTIONS = "attributions"
    const val RADAR_MAKER = "radarMaker"
    const val LAMP_TRANSFER = "lampTransfer"
    const val TIER_LIST = "tierList?code={code}"

    const val IIDX_VIEWER = "viewer/iidx?title={title}&playType={playType}&level={level}&date={date}"
    const val SDVX_VIEWER = "viewer/sdvx?title={title}&date={date}&difficulty={difficulty}"
    const val POLARIS_CHORD_VIEWER = "viewer/polaris?title={title}&date={date}&difficulty={difficulty}"
    const val DDR_VIEWER = "viewer/ddr?songIndex={songIndex}&date={date}&style={style}&difficulty={difficulty}"
    const val TEXTAGE_VIEWER = "viewer/textage?legacy={legacy}&chart={chart}"
    const val SDVX_IN_VIEWER = "viewer/sdvxin?legacy={legacy}&viewer={viewer}&data={data}"
    const val TOWER = "tower?mode={mode}"
    const val IIDX_ANALYTICS = "analytics/iidx/{detail}?param={param}"
    const val CHART_ANALYTICS = "analytics/chart/{game}/{detail}?param={param}"
    const val GOAL_DETAIL = "analytics/goals/{id}"

    const val ACTIVE_SESSION = "sessions/active?capture={capture}"
    const val SESSION_DETAIL = "sessions/detail/{id}"
    const val CAPTURED_PLAY = "sessions/play/{id}"
    const val CAPTURED_PLAY_EDITOR = "sessions/edit/{id}"
    const val SDVX_CAPTURED_PLAY = "sessions/sdvx/play/{id}"
    const val SDVX_CAPTURED_PLAY_EDITOR = "sessions/sdvx/edit/{id}"

    const val IIDX_DETAIL_CLEAR_TYPE_OVERVIEW = "clearTypeOverview"
    const val IIDX_DETAIL_GRADE_BREAKDOWN = "gradeBreakdown"
    const val IIDX_DETAIL_CLEAR_TYPE_LEVEL = "clearTypeLevel"
    const val IIDX_DETAIL_DJ_LEVEL_LEVEL = "djLevelLevel"
    const val IIDX_DETAIL_NEW_ENTRIES = "newEntries"
    const val IIDX_DETAIL_PROGRESS = "progress"

    const val CHART_DETAIL_CLEAR_BREAKDOWN = "clearBreakdown"
    const val CHART_DETAIL_GRADE_BREAKDOWN = "gradeBreakdown"
    const val CHART_DETAIL_NEW_HIGH_SCORES = "newHighScores"
    const val CHART_DETAIL_NEW_CLEARS = "newClears"
    const val CHART_DETAIL_NEW_GRADES = "newGrades"
    const val CHART_DETAIL_TREND = "trend"

    const val TOWER_RECENT = "recent"
    const val TOWER_TOTALS = "totals"

    fun iidxViewer(title: String, playType: String, level: String, date: Long): String =
        "viewer/iidx?title=${Uri.encode(title)}&playType=${Uri.encode(playType)}" +
            "&level=${Uri.encode(level)}&date=$date"

    fun sdvxViewer(title: String, date: Long, difficulty: String): String =
        "viewer/sdvx?title=${Uri.encode(title)}&date=$date&difficulty=${Uri.encode(difficulty)}"

    fun polarisChordViewer(title: String, date: Long, difficulty: String): String =
        "viewer/polaris?title=${Uri.encode(title)}&date=$date&difficulty=${Uri.encode(difficulty)}"

    fun ddrViewer(songIndex: String, date: Long, style: String, difficulty: String): String =
        "viewer/ddr?songIndex=${Uri.encode(songIndex)}&date=$date" +
            "&style=${Uri.encode(style)}&difficulty=${Uri.encode(difficulty)}"

    fun textageViewer(legacyURL: String?, chartViewerURL: String?): String =
        "viewer/textage?legacy=${Uri.encode(legacyURL.orEmpty())}&chart=${Uri.encode(chartViewerURL.orEmpty())}"

    fun sdvxInViewer(chart: SDVXInChart): String =
        "viewer/sdvxin?legacy=${Uri.encode(chart.legacyPageURL)}" +
            "&viewer=${Uri.encode(chart.viewerPageURL)}&data=${Uri.encode(chart.viewerDataURL)}"

    fun tierList(code: String = ""): String = "tierList?code=${Uri.encode(code)}"

    fun tower(mode: String): String = "tower?mode=$mode"

    fun iidxAnalytics(detail: String, param: String = ""): String =
        "analytics/iidx/$detail?param=${Uri.encode(param)}"

    fun goalDetail(id: String): String = "analytics/goals/${Uri.encode(id)}"

    fun activeSession(isCapturing: Boolean = false): String = "sessions/active?capture=$isCapturing"

    fun sessionDetail(id: String): String = "sessions/detail/$id"

    fun capturedPlay(play: SessionPlay): String = when (play) {
        is CapturedPlay -> "sessions/play/${play.id}"
        is SDVXCapturedPlay -> "sessions/sdvx/play/${play.id}"
    }

    fun capturedPlayEditor(play: SessionPlay): String = when (play) {
        is CapturedPlay -> "sessions/edit/${play.id}"
        is SDVXCapturedPlay -> "sessions/sdvx/edit/${play.id}"
    }

    fun chartAnalytics(game: Game, detail: String, param: String = ""): String =
        "analytics/chart/${game.id}/$detail?param=${Uri.encode(param)}"
}
