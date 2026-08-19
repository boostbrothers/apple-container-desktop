use crate::commands::system::container_version;
use serde::Serialize;

#[derive(Debug, Serialize, Clone)]
pub struct ContainerVersion {
    pub version: String,
}

#[tauri::command]
pub async fn get_container_version() -> Result<ContainerVersion, String> {
    Ok(ContainerVersion {
        version: container_version().await,
    })
}
