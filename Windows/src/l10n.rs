use std::collections::HashMap;
use std::sync::OnceLock;

static STRINGS: OnceLock<HashMap<String, String>> = OnceLock::new();
static FALLBACK: OnceLock<HashMap<String, String>> = OnceLock::new();
static LOCALE: OnceLock<&'static str> = OnceLock::new();

const EN: &str = include_str!("../assets/strings/en.json");
const JA: &str = include_str!("../assets/strings/ja.json");
const ZH_HANT: &str = include_str!("../assets/strings/zh-Hant.json");

pub fn init(language: &str) {
    let lower = language.to_lowercase();
    let (locale, source) = if lower.starts_with("ja") {
        ("ja", JA)
    } else if lower.starts_with("zh") && (lower.contains("tw") || lower.contains("hk") || lower.contains("hant")) {
        ("zh-Hant", ZH_HANT)
    } else {
        ("en", EN)
    };
    LOCALE.set(locale).ok();
    STRINGS.set(serde_json::from_str(source).unwrap_or_default()).ok();
    FALLBACK.set(serde_json::from_str(EN).unwrap_or_default()).ok();
}

pub fn locale() -> &'static str {
    LOCALE.get().copied().unwrap_or("en")
}

pub fn is_japanese() -> bool {
    locale() == "ja"
}

pub fn t(key: &str) -> String {
    STRINGS
        .get()
        .and_then(|strings| strings.get(key))
        .or_else(|| FALLBACK.get().and_then(|strings| strings.get(key)))
        .cloned()
        .unwrap_or_else(|| key.to_string())
}

pub fn tf(key: &str, arguments: &[&str]) -> String {
    let template = t(key);
    let mut result = String::with_capacity(template.len() + 16);
    let mut chars = template.chars().peekable();
    let mut next = 0;
    while let Some(ch) = chars.next() {
        if ch != '%' {
            result.push(ch);
            continue;
        }
        let mut spec = String::new();
        while let Some(&peeked) = chars.peek() {
            spec.push(peeked);
            chars.next();
            if peeked == '@' || peeked == 'd' || peeked == '%' {
                break;
            }
        }
        if spec == "%" {
            result.push('%');
            continue;
        }
        let index = match spec.split_once('$') {
            Some((position, _)) => position.parse::<usize>().map(|p| p - 1).unwrap_or(next),
            None => next,
        };
        next = index + 1;
        result.push_str(arguments.get(index).copied().unwrap_or(""));
    }
    result
}
