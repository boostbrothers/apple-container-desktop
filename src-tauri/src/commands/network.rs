use crate::cli::executor::{container_cmd, CliExecutor};
use crate::cli::types::{NetworkListEntry, Network};

#[tauri::command]
pub async fn list_networks() -> Result<Vec<Network>, String> {
    let stdout = CliExecutor::run(container_cmd(), &["network", "list", "--format", "json"]).await?;
    let trimmed = stdout.trim();
    if trimmed.is_empty() {
        return Ok(Vec::new());
    }
    // Apple Container returns a JSON array
    let entries: Vec<NetworkListEntry> = serde_json::from_str(trimmed)
        .map_err(|e| format!("Failed to parse network list: {}", e))?;
    Ok(entries.into_iter().map(Network::from).collect())
}

#[tauri::command]
pub async fn create_network(name: String) -> Result<String, String> {
    // Apple Container's `network create` does not accept a --driver flag.
    // Networks are always vmnet-backed; the CLI rejects unknown options.
    CliExecutor::run(container_cmd(), &["network", "create", &name]).await
}

#[tauri::command]
pub async fn remove_network(id: String) -> Result<(), String> {
    CliExecutor::run(container_cmd(), &["network", "delete", &id]).await?;
    Ok(())
}

#[tauri::command]
pub async fn prune_networks() -> Result<String, String> {
    CliExecutor::run(container_cmd(), &["network", "prune"]).await
}
