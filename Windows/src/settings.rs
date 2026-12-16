use serde_json::{Map, Value};
use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

struct Store {
    path: PathBuf,
    values: Map<String, Value>,
}

static STORE: OnceLock<Mutex<Store>> = OnceLock::new();

pub fn data_dir() -> PathBuf {
    let directory = dirs::data_dir().unwrap_or_else(|| PathBuf::from(".")).join("DJDX");
    std::fs::create_dir_all(&directory).ok();
    directory
}

pub fn init() {
    let path = data_dir().join("settings.json");
    let values = std::fs::read_to_string(&path)
        .ok()
        .and_then(|text| serde_json::from_str::<Map<String, Value>>(&text).ok())
        .unwrap_or_default();
    STORE.set(Mutex::new(Store { path, values })).ok();
}

fn with<R>(f: impl FnOnce(&mut Store) -> R) -> R {
    let mut store = STORE.get().expect("settings are not loaded").lock().unwrap_or_else(|e| e.into_inner());
    f(&mut store)
}

fn write(key: &str, value: Value) {
    with(|store| {
        if store.values.get(key) == Some(&value) {
            return;
        }
        store.values.insert(key.to_string(), value);
        if let Ok(text) = serde_json::to_string_pretty(&store.values) {
            std::fs::write(&store.path, text).ok();
        }
    });
}

pub fn remove_prefix(prefix: &str) {
    with(|store| {
        store.values.retain(|key, _| !key.starts_with(prefix));
        if let Ok(text) = serde_json::to_string_pretty(&store.values) {
            std::fs::write(&store.path, text).ok();
        }
    });
}

pub fn bool(key: &str, default: bool) -> bool {
    with(|store| store.values.get(key).and_then(Value::as_bool)).unwrap_or(default)
}

pub fn set_bool(key: &str, value: bool) {
    write(key, Value::Bool(value));
}

pub fn int(key: &str, default: i64) -> i64 {
    with(|store| store.values.get(key).and_then(Value::as_i64)).unwrap_or(default)
}

pub fn set_int(key: &str, value: i64) {
    write(key, Value::from(value));
}

pub fn string(key: &str, default: &str) -> String {
    with(|store| store.values.get(key).and_then(Value::as_str).map(str::to_string)).unwrap_or_else(|| default.to_string())
}

pub fn set_string(key: &str, value: &str) {
    write(key, Value::from(value));
}

pub fn set(key: &str) -> BTreeSet<String> {
    with(|store| {
        store.values.get(key).and_then(Value::as_array).map(|values| {
            values.iter().filter_map(Value::as_str).map(str::to_string).collect()
        })
    })
    .unwrap_or_default()
}

pub fn set_set(key: &str, value: &BTreeSet<String>) {
    write(key, Value::Array(value.iter().map(|item| Value::from(item.as_str())).collect()));
}

pub fn toggle_in_set(key: &str, item: &str) {
    let mut values = set(key);
    if !values.remove(item) {
        values.insert(item.to_string());
    }
    set_set(key, &values);
}
