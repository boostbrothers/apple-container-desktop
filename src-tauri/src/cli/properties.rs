//! Access to `container system property`.
//!
//! Apple Container 1.0.0 removed the `get` and `set` subcommands — only `list`
//! remains, and it prints flat TOML:
//!
//! ```text
//! [build]
//! cpus = 2
//! memory = "2048mb"
//! ```
//!
//! Reads go through [`list`], which flattens that into dotted keys
//! (`build.cpus`). Writes have no replacement on 1.0.0; see [`SET_UNSUPPORTED`].

use std::collections::HashMap;

use crate::cli::executor::{container_cmd, CliExecutor};

/// Shown to the user when a setting cannot be written.
pub const SET_UNSUPPORTED: &str = "Apple Container 1.0.0 removed `container system property set`, \
so this setting cannot be changed from the app. Values shown here are read-only.";

/// Read every system property as dotted `section.key` → value pairs.
/// Returns an empty map when the CLI is unavailable or the services are stopped.
pub async fn list() -> HashMap<String, String> {
    let output = CliExecutor::run(container_cmd(), &["system", "property", "list"])
        .await
        .unwrap_or_default();
    parse(&output)
}

/// Read a single property, e.g. `container.cpus`. Empty string when unset.
pub async fn get(key: &str) -> String {
    list().await.get(key).cloned().unwrap_or_default()
}

// ponytail: 20 lines of line-splitting instead of a `toml` dependency — the output
// is two levels deep with no arrays or nested tables. Swap in a parser if that changes.
fn parse(output: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let mut section = String::new();
    for line in output.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some(name) = line.strip_prefix('[').and_then(|l| l.strip_suffix(']')) {
            section = name.trim().to_string();
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let value = value.trim().trim_matches('"').to_string();
        let key = key.trim();
        let dotted = if section.is_empty() {
            key.to_string()
        } else {
            format!("{}.{}", section, key)
        };
        map.insert(dotted, value);
    }
    map
}

#[cfg(test)]
mod tests {
    use super::parse;

    /// Real `container system property list` output from Apple Container 1.0.0.
    const LIST: &str = r#"
[build]
cpus = 2
image = "ghcr.io/apple/container-builder-shim/builder:0.12.0"
memory = "2048mb"
rosetta = true

[container]
cpus = 4
memory = "1gb"

[dns]

[registry]
domain = "docker.io"
"#;

    #[test]
    fn flattens_sections_into_dotted_keys() {
        let p = parse(LIST);
        assert_eq!(p.get("container.cpus").map(String::as_str), Some("4"));
        assert_eq!(p.get("container.memory").map(String::as_str), Some("1gb"));
        assert_eq!(p.get("build.cpus").map(String::as_str), Some("2"));
        assert_eq!(p.get("build.memory").map(String::as_str), Some("2048mb"));
        assert_eq!(p.get("registry.domain").map(String::as_str), Some("docker.io"));
        // An empty section contributes no keys.
        assert_eq!(p.get("dns.domain"), None);
        // Quotes are stripped, bare values are left alone.
        assert_eq!(p.get("build.rosetta").map(String::as_str), Some("true"));
    }
}
