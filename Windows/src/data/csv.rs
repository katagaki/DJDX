use std::collections::{HashMap, HashSet};

pub type Row = HashMap<String, String>;

pub struct ParsedCsv {
    pub headers: HashSet<String>,
    pub rows: Vec<Row>,
}

pub fn parse(csv: &str) -> ParsedCsv {
    let content = csv.trim_start_matches('\u{feff}').replace("\r\n", "\n");
    let lines = join_quoted_lines(content.split('\n'));
    let Some(first) = lines.first() else {
        return ParsedCsv { headers: HashSet::new(), rows: Vec::new() };
    };
    let headers: Vec<String> = parse_line(first).into_iter().map(|header| header.trim().to_string()).collect();
    let header_set: HashSet<String> = headers.iter().filter(|header| !header.is_empty()).cloned().collect();
    let rows = lines
        .iter()
        .skip(1)
        .filter(|line| !line.trim().is_empty())
        .map(|line| {
            let cells = parse_line(line);
            let mut row = Row::new();
            for (index, header) in headers.iter().enumerate() {
                if let Some(cell) = cells.get(index) {
                    let value = cell.trim();
                    if !value.is_empty() {
                        row.insert(header.clone(), value.to_string());
                    }
                }
            }
            row
        })
        .collect();
    ParsedCsv { headers: header_set, rows }
}

fn join_quoted_lines<'a>(raw: impl Iterator<Item = &'a str>) -> Vec<String> {
    let mut lines = Vec::new();
    let mut pending = String::new();
    for raw_line in raw {
        let candidate = if pending.is_empty() {
            raw_line.to_string()
        } else {
            format!("{pending}\n{raw_line}")
        };
        if candidate.matches('"').count() % 2 == 0 {
            lines.push(candidate);
            pending.clear();
        } else {
            pending = candidate;
        }
    }
    if !pending.is_empty() {
        lines.push(pending);
    }
    lines
}

fn parse_line(line: &str) -> Vec<String> {
    let mut cells = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let chars: Vec<char> = line.chars().collect();
    let mut index = 0;
    while index < chars.len() {
        let ch = chars[index];
        if ch == '"' && in_quotes && chars.get(index + 1) == Some(&'"') {
            current.push('"');
            index += 1;
        } else if ch == '"' {
            in_quotes = !in_quotes;
        } else if ch == ',' && !in_quotes {
            cells.push(std::mem::take(&mut current));
        } else {
            current.push(ch);
        }
        index += 1;
    }
    cells.push(current);
    cells
}

pub fn int(row: &Row, key: &str) -> i32 {
    row.get(key).and_then(|value| value.parse().ok()).unwrap_or(0)
}

pub fn text(row: &Row, key: &str) -> String {
    row.get(key).cloned().unwrap_or_default()
}

pub fn text_or(row: &Row, key: &str, default: &str) -> String {
    row.get(key).cloned().unwrap_or_else(|| default.to_string())
}
