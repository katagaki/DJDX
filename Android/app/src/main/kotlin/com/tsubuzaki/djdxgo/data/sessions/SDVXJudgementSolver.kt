package com.tsubuzaki.djdxgo.data.sessions

import kotlin.math.roundToInt

data class SDVXJudgements(
    val sCritical: Int = 0,
    val critical: Int = 0,
    val near: Int = 0,
    val error: Int = 0
) {
    val total: Int get() = sCritical + critical + near + error

    val score: Int
        get() = if (total > 0) (10_000_000L * (2L * (sCritical + critical) + near) / (2L * total)).toInt() else 0

    internal operator fun get(index: Int): Int = when (index) {
        0 -> sCritical
        1 -> critical
        2 -> near
        else -> error
    }

    internal fun with(index: Int, value: Int): SDVXJudgements = when (index) {
        0 -> copy(sCritical = value)
        1 -> copy(critical = value)
        2 -> copy(near = value)
        else -> copy(error = value)
    }
}

internal data class SDVXJudgementSolution(val judgements: SDVXJudgements, val score: Int, val confidence: Double)

internal object SDVXJudgementSolver {
    private data class Candidate(val value: Int, val support: Int)

    private data class Combination(val judgements: SDVXJudgements, val support: Int, val weakest: Int)

    private const val PERFECT = 10_000_000

    fun solve(values: Map<String, Int>, score: Int?, isCrash: Boolean = false): SDVXJudgementSolution? {
        val headline = score?.takeIf { it in 1..PERFECT }
        val candidates = candidates(values).toMutableList()
        if (headline == PERFECT) {
            candidates[2] = listOf(Candidate(0, 2))
            candidates[3] = listOf(Candidate(0, 2))
        }
        val combinations = combinations(candidates)

        if (headline != null) {
            val exact = combinations.filter { it.judgements.score == headline }
                .map { it.judgements to it.support + evidence(it.judgements, values) }
                .sortedByDescending { it.second }
            if (exact.isNotEmpty()) {
                val isAmbiguous = exact.getOrNull(1)?.second == exact[0].second
                return SDVXJudgementSolution(exact[0].first, headline, if (isAmbiguous) 0.5 else 1.0)
            }
        }
        combinations.firstOrNull { it.weakest >= 2 }?.judgements?.takeIf { it.total > 0 }?.let { agreed ->
            if (!isCrash) return SDVXJudgementSolution(agreed, agreed.score, if (headline == null) 0.9 else 0.8)
            // A crash can end the chart early, so the displayed score also counts notes that were never judged.
            val displayed = headline?.takeIf { it < agreed.score }
            return SDVXJudgementSolution(agreed, displayed ?: agreed.score, if (displayed == null) 0.5 else 0.9)
        }
        if (!isCrash && headline != null) complete(candidates, headline)?.let { return it }
        combinations.maxByOrNull { it.support }?.judgements?.takeIf { it.total > 0 }?.let {
            return SDVXJudgementSolution(it, headline ?: it.score, 0.4)
        }
        return headline?.let { SDVXJudgementSolution(SDVXJudgements(), it, 0.4) }
    }

    fun exScore(values: Map<String, Int>, judgements: SDVXJudgements, recognized: Int?): Int {
        val computed = exScores(values, judgements)
        if (recognized != null && recognized in computed) return recognized
        if (computed.size == 2 && computed[0] == computed[1]) return computed[0]
        return recognized ?: computed.firstOrNull() ?: 0
    }

    private fun evidence(judgements: SDVXJudgements, values: Map<String, Int>): Int {
        var evidence = 0
        if (judgements.error == 0 && values["max_chain"] == judgements.total) evidence += 2
        if (values["ex_score"]?.let { it in exScores(values, judgements) } == true) evidence += 2
        return evidence
    }

    private fun exScores(values: Map<String, Int>, judgements: SDVXJudgements): List<Int> {
        if (judgements.sCritical <= 0) return emptyList()
        return listOfNotNull(
            values["chip_scritical"],
            values.sum("long_scritical", "tsumami_scritical")?.let { judgements.sCritical - it }
        ).filter { it in 0..judgements.sCritical }.map {
            5 * it + 4 * judgements.critical + 2 * judgements.near + 2 * (judgements.sCritical - it)
        }
    }

    private fun Map<String, Int>.sum(vararg labels: String): Int? = labels.sumOf { this[it] ?: return null }

    private fun candidates(values: Map<String, Int>): List<List<Candidate>> {
        fun merged(vararg options: Int?) = options.filterNotNull().groupingBy { it }.eachCount()
            .map { Candidate(it.key, it.value) }

        val near = merged(values["chip_near"], values.sum("early_near", "late_near"))
        val error = merged(
            values.sum("chip_error", "long_error", "tsumami_error"), values.sum("early_error", "late_error")
        )
        if (values["total_critical"] != null || values["long_critical"] != null) {
            return listOf(
                listOf(Candidate(0, 2)),
                merged(values["total_critical"], values.sum("chip_critical", "long_critical", "tsumami_critical")),
                near, error
            )
        }
        return listOf(
            merged(values["total_scritical"], values.sum("chip_scritical", "long_scritical", "tsumami_scritical")),
            merged(values["chip_critical"], values.sum("early_critical", "late_critical")),
            near, error
        )
    }

    private fun combinations(candidates: List<List<Candidate>>): List<Combination> =
        candidates.foldIndexed(listOf(Combination(SDVXJudgements(), 0, Int.MAX_VALUE))) { index, results, options ->
            results.flatMap { result ->
                options.map {
                    Combination(
                        result.judgements.with(index, it.value), result.support + it.support,
                        minOf(result.weakest, it.support)
                    )
                }
            }
        }

    private fun complete(candidates: List<List<Candidate>>, score: Int): SDVXJudgementSolution? {
        var best: SDVXJudgementSolution? = null
        var bestSupport = 0
        for (unknown in candidates.indices) {
            val options = candidates.toMutableList().also { it[unknown] = listOf(Candidate(0, 0)) }
            for (combination in combinations(options)) {
                val judgements = fill(unknown, combination.judgements, score) ?: continue
                if (best != null && combination.support <= bestSupport) continue
                val agreed = options.withIndex().count { (index, option) ->
                    option.any { it.support >= 2 && it.value == combination.judgements[index] }
                }
                best = SDVXJudgementSolution(judgements, score, if (agreed >= 2) 0.75 else 0.5)
                bestSupport = combination.support
            }
        }
        return best
    }

    private fun fill(index: Int, judgements: SDVXJudgements, score: Int): SDVXJudgements? {
        val hits = (judgements.sCritical + judgements.critical).toDouble()
        val near = judgements.near.toDouble()
        val error = judgements.error.toDouble()
        val doubled = score * 2.0
        val estimate = when (index) {
            3 -> 1e7 * (2 * hits + near) / doubled - hits - near
            2 -> (2e7 * hits - doubled * (hits + error)) / (doubled - 1e7)
            else -> (doubled * (near + error) - 1e7 * near) / (2e7 - doubled) - hits
        }
        if (!estimate.isFinite() || estimate <= -1 || estimate >= 10_000) return null
        return judgements.with(index, maxOf(0, estimate.roundToInt())).takeIf { it.score == score }
    }
}
