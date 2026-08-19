use crate::cli::executor::CliExecutor;
use crate::cli::properties;
use crate::cli::types::{HostInfo, ResourceSettings};

#[tauri::command]
pub async fn get_resource_settings() -> Result<ResourceSettings, String> {
    // One `property list` call covers all four keys; 1.0.0 has no `property get`.
    let props = properties::list().await;
    let read = |key: &str| props.get(key).cloned().unwrap_or_default();
    Ok(ResourceSettings {
        container_cpus: read("container.cpus"),
        container_memory: read("container.memory"),
        build_cpus: read("build.cpus"),
        build_memory: read("build.memory"),
    })
}

#[tauri::command]
pub async fn get_host_info() -> Result<HostInfo, String> {
    let cpu_str = CliExecutor::run("sysctl", &["-n", "hw.ncpu"]).await?;
    let cpus: u32 = cpu_str
        .trim()
        .parse()
        .map_err(|e| format!("Failed to parse CPU count: {}", e))?;

    let mem_str = CliExecutor::run("sysctl", &["-n", "hw.memsize"]).await?;
    let mem_bytes: u64 = mem_str
        .trim()
        .parse()
        .map_err(|e| format!("Failed to parse memory: {}", e))?;

    Ok(HostInfo {
        cpus,
        memory_gib: mem_bytes as f64 / 1_073_741_824.0,
    })
}

#[tauri::command]
pub async fn apply_resource_settings(
    _container_cpus: String,
    _container_memory: String,
    _build_cpus: String,
    _build_memory: String,
) -> Result<(), String> {
    Err(properties::SET_UNSUPPORTED.to_string())
}
