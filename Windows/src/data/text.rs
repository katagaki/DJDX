use unicode_normalization::UnicodeNormalization;
use unicode_normalization::char::is_combining_mark;

const REPLACEMENTS: &[(&str, &str)] = &[
    ("Ø", "O"), ("ø", "o"), ("！", "!"), ("？", "?"), ("（", "("), ("）", ")"), ("：", ":"), ("／", "/"),
    ("，", ","), ("〜", "~"), ("ー", "-"), ("　", ""), (" ", ""), ("・", "•"), ("‘", "'"), ("’", "'"),
    ("“", "\""), ("”", "\""), ("¡", "!"), ("■", ""), ("□", ""), ("★", ""), ("☆", ""), ("♥", ""), ("♡", ""),
    ("♨", ""), ("♫", ""), ("♪", ""), ("†", ""), ("‡", ""), ("§", "ss"), ("Ʞ", "K"), ("ꓘ", "K"), ("И", "N"),
    ("и", "n"), ("Ё", "E"), ("ё", "e"), ("Ф", "O"), ("ф", "o"), ("Χ", "X"), ("χ", "x"), ("Τ", "T"),
    ("τ", "t"), ("Ε", "E"), ("ε", "e"), ("Λ", "L"), ("λ", "l"), ("Ο", "O"), ("ο", "o"), ("Σ", "S"),
    ("σ", "s"), ("ς", "s"),
];

pub fn compact(value: &str) -> String {
    let mut result: String = value.nfkc().collect();
    for (from, to) in REPLACEMENTS {
        if result.contains(from) {
            result = result.replace(from, to);
        }
    }
    result.nfd().filter(|ch| !is_combining_mark(*ch)).collect::<String>().to_lowercase()
}

pub fn ddr_compact(value: &str) -> String {
    let mut stripped = String::with_capacity(value.len());
    let mut depth = 0;
    for ch in value.chars() {
        match ch {
            '【' => depth += 1,
            '】' if depth > 0 => depth -= 1,
            _ if depth == 0 => stripped.push(ch),
            _ => {}
        }
    }
    compact(&strip_wiki_footnote(&stripped, false))
}

pub fn strip_wiki_footnote(title: &str, trim: bool) -> String {
    let source = if trim { title.trim_end() } else { title };
    let digits = source.chars().rev().take_while(|ch| ch.is_ascii_digit()).count();
    if digits > 0 {
        let head = &source[..source.len() - digits];
        if let Some(stripped) = head.strip_suffix('*') {
            return if trim { stripped.trim().to_string() } else { stripped.to_string() };
        }
    }
    if trim { title.trim().to_string() } else { title.to_string() }
}

fn lookalike(ch: char) -> Option<&'static str> {
    Some(match ch {
        'ø' => "o", 'æ' => "ae", 'œ' => "oe", 'ß' | '§' => "ss", 'Ʞ' | 'ꓘ' => "k", 'и' => "n", 'ё' => "e",
        'ф' => "o", 'я' => "r", 'д' => "a", 'χ' => "x", 'τ' => "t", 'ε' => "e", 'λ' => "l", 'ο' => "o",
        'σ' | 'ς' => "s", 'α' => "a", 'β' => "b", 'μ' => "u", 'ω' => "w", '×' => "x", 'ı' => "i", 'ł' => "l",
        'đ' | 'ð' => "d", 'þ' => "th", 'ç' => "c",
        _ => return None,
    })
}

pub fn title_key(title: &str) -> String {
    let cleaned = strip_wiki_footnote(title, true);
    let folded: String =
        cleaned.nfkc().collect::<String>().nfd().filter(|ch| !is_combining_mark(*ch)).collect::<String>().to_lowercase();
    let mut key = String::with_capacity(folded.len());
    for ch in folded.chars() {
        if let Some(mapped) = lookalike(ch) {
            key.push_str(mapped);
        } else if ch.is_alphanumeric() {
            key.push(ch);
        }
    }
    match key.as_str() {
        "code0" => "codeo".into(),
        "act0" => "acto".into(),
        "火影" => "焱影".into(),
        "crossroadleftstory" => "crossroad".into(),
        _ => key,
    }
}

pub fn edit_ratio(a: &str, b: &str) -> f64 {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    let max = a.len().max(b.len());
    if max == 0 {
        return 0.0;
    }
    let mut previous: Vec<usize> = (0..=b.len()).collect();
    let mut current = vec![0; b.len() + 1];
    for i in 1..=a.len() {
        current[0] = i;
        for j in 1..=b.len() {
            let cost = if a[i - 1] == b[j - 1] { 0 } else { 1 };
            current[j] = (current[j - 1] + 1).min(previous[j] + 1).min(previous[j - 1] + cost);
        }
        previous.copy_from_slice(&current);
    }
    previous[b.len()] as f64 / max as f64
}
