use crate::cli::executor::{container_cmd, CliExecutor, EXTENDED_PATH};
use crate::cli::properties;
use serde::Serialize;

#[derive(Debug, Serialize, Clone)]
pub struct RegistryEntry {
    pub registry: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct RegistrySettings {
    pub registries: Vec<RegistryEntry>,
    pub default_domain: String,
}

#[tauri::command]
pub async fn get_registry_settings() -> Result<RegistrySettings, String> {
    let output = CliExecutor::run(container_cmd(), &["registry", "list"])
        .await
        .unwrap_or_default();
    // 1.0.0 prints a table: "HOSTNAME  USERNAME  MODIFIED  CREATED" then one row per
    // login. Skip the header and keep only the first column.
    let registries: Vec<RegistryEntry> = output
        .lines()
        .skip(1)
        .filter_map(|l| l.split_whitespace().next())
        .map(|r| RegistryEntry {
            registry: r.to_string(),
        })
        .collect();
    let default_domain = properties::get("registry.domain").await;
    Ok(RegistrySettings {
        registries,
        default_domain,
    })
}

#[tauri::command]
pub async fn registry_login(
    registry: String,
    username: String,
    password: String,
) -> Result<(), String> {
    use tokio::io::AsyncWriteExt;
    use tokio::process::Command;

    let mut child = Command::new(container_cmd())
        .args([
            "registry",
            "login",
            &registry,
            "-u",
            &username,
            "--password-stdin",
        ])
        .env("PATH", &*EXTENDED_PATH)
        .stdin(std::process::Stdio::piped())
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .spawn()
        .map_err(|e| format!("Failed to spawn: {}", e))?;

    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(password.as_bytes())
            .await
            .map_err(|e| format!("Failed to write password: {}", e))?;
    }

    let output = child
        .wait_with_output()
        .await
        .map_err(|e| format!("Failed to wait: {}", e))?;
    if output.status.success() {
        Ok(())
    } else {
        let stderr = String::from_utf8_lossy(&output.stderr);
        Err(format!("Login failed: {}", stderr))
    }
}

#[tauri::command]
pub async fn registry_logout(registry: String) -> Result<(), String> {
    CliExecutor::run(container_cmd(), &["registry", "logout", &registry]).await?;
    Ok(())
}

#[tauri::command]
pub async fn set_default_registry(_domain: String) -> Result<(), String> {
    Err(properties::SET_UNSUPPORTED.to_string())
}
