use crate::cli::executor::{container_cmd, CliExecutor};
use crate::cli::types::SystemStatus;

/// Read the CLI version.
///
/// Apple Container 1.0.0 prints a table from `system version`:
///
/// ```text
/// COMPONENT            VERSION  BUILD    COMMIT
/// container            1.0.0    release  unspecified
/// container-apiserver  ...      release  unspecified
/// ```
///
/// Take the VERSION cell of the `container` row. Older CLIs printed a single
/// line, which the trimmed-output fallback still handles.
pub async fn container_version() -> String {
    let Ok(output) = CliExecutor::run(container_cmd(), &["system", "version"]).await else {
        return String::new();
    };
    output
        .lines()
        .filter_map(|line| {
            let mut cols = line.split_whitespace();
            let component = cols.next()?;
            let version = cols.next()?;
            (component == "container").then(|| version.to_string())
        })
        .next()
        .unwrap_or_else(|| output.trim().to_string())
}

#[tauri::command]
pub async fn system_status() -> Result<SystemStatus, String> {
    // `system status` exits non-zero when the services are not running.
    match CliExecutor::run(container_cmd(), &["system", "status"]).await {
        Ok(stdout) => Ok(SystemStatus {
            running: stdout.to_lowercase().contains("running"),
            version: container_version().await,
        }),
        Err(_) => Ok(SystemStatus::stopped()),
    }
}

#[tauri::command]
pub async fn system_start() -> Result<(), String> {
    CliExecutor::run(container_cmd(), &["system", "start"]).await?;
    Ok(())
}

#[tauri::command]
pub async fn system_stop() -> Result<(), String> {
    CliExecutor::run(container_cmd(), &["system", "stop"]).await?;
    Ok(())
}

#[tauri::command]
pub async fn system_restart() -> Result<(), String> {
    CliExecutor::run(container_cmd(), &["system", "stop"]).await.ok();
    CliExecutor::run(container_cmd(), &["system", "start"]).await?;
    Ok(())
}
