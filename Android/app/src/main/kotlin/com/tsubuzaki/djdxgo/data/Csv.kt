package com.tsubuzaki.djdxgo.data

object Csv {

    data class ParsedCsv(
        val headers: Set<String>,
        val rows: List<Map<String, String>>
    )

    fun parse(csv: String): ParsedCsv {
        val content = csv.removePrefix("\uFEFF").replace("\r\n", "\n")
        val lines = joinQuotedLines(content.split("\n"))
        if (lines.isEmpty()) return ParsedCsv(emptySet(), emptyList())
        val headers = parseLine(lines.first()).map { it.trim() }
        val rows = lines.drop(1)
            .filter { it.isNotBlank() }
            .map { line ->
                val cells = parseLine(line)
                buildMap {
                    headers.forEachIndexed { index, header ->
                        val value = cells.getOrNull(index)?.trim() ?: return@forEachIndexed
                        if (value.isNotEmpty()) put(header, value)
                    }
                }
            }
        return ParsedCsv(headers.filter { it.isNotEmpty() }.toSet(), rows)
    }

    fun keyedRows(csv: String): List<Map<String, String>> = parse(csv).rows

    private fun joinQuotedLines(rawLines: List<String>): List<String> {
        val lines = mutableListOf<String>()
        var pending = ""
        for (rawLine in rawLines) {
            val candidate = if (pending.isEmpty()) rawLine else "$pending\n$rawLine"
            if (candidate.count { it == '"' } % 2 == 0) {
                lines.add(candidate)
                pending = ""
            } else {
                pending = candidate
            }
        }
        if (pending.isNotEmpty()) lines.add(pending)
        return lines
    }

    private fun parseLine(line: String): List<String> {
        val cells = mutableListOf<String>()
        val current = StringBuilder()
        var inQuotes = false
        var index = 0
        while (index < line.length) {
            val char = line[index]
            when {
                char == '"' && inQuotes && index + 1 < line.length && line[index + 1] == '"' -> {
                    current.append('"')
                    index++
                }
                char == '"' -> inQuotes = !inQuotes
                char == ',' && !inQuotes -> {
                    cells.add(current.toString())
                    current.clear()
                }
                else -> current.append(char)
            }
            index++
        }
        cells.add(current.toString())
        return cells
    }
}
