use serde::{Deserialize, Serialize};

/// Raw JSON from `container list --format json` (Apple Container 1.0.0).
/// Shape: { id, configuration: { id, image, publishedPorts, labels, creationDate, ... },
///          status: { state, startedDate, networks: [...] } }
/// Pre-1.0 kept `status` as a plain string with `startedDate`/`networks` at the top
/// level; both layouts are accepted so a downgraded CLI still parses.
#[derive(Debug, Deserialize)]
pub struct ContainerListEntry {
    #[serde(default)]
    pub status: ContainerStatusField,
    #[serde(default)]
    pub configuration: Option<ContainerListConfig>,
    /// Pre-1.0 top-level networks. 1.0.0 moves these under `status`.
    #[serde(default)]
    pub networks: Vec<ContainerListNetwork>,
}

/// `status` is an object in 1.0.0 and a bare string before it.
#[derive(Debug, Deserialize)]
#[serde(untagged)]
pub enum ContainerStatusField {
    Object(ContainerListStatus),
    Text(String),
}

impl Default for ContainerStatusField {
    fn default() -> Self {
        ContainerStatusField::Object(ContainerListStatus::default())
    }
}

impl ContainerStatusField {
    pub fn state(&self) -> &str {
        match self {
            ContainerStatusField::Object(s) => &s.state,
            ContainerStatusField::Text(s) => s,
        }
    }

    /// ISO-8601 timestamp of when the container started, when running.
    pub fn started_date(&self) -> Option<&str> {
        match self {
            ContainerStatusField::Object(s) => s.started_date.as_deref(),
            ContainerStatusField::Text(_) => None,
        }
    }

    pub fn networks(&self) -> &[ContainerListNetwork] {
        match self {
            ContainerStatusField::Object(s) => &s.networks,
            ContainerStatusField::Text(_) => &[],
        }
    }
}

#[derive(Debug, Default, Deserialize)]
pub struct ContainerListStatus {
    #[serde(default)]
    pub state: String,
    #[serde(default, rename = "startedDate")]
    pub started_date: Option<String>,
    #[serde(default)]
    pub networks: Vec<ContainerListNetwork>,
}

#[derive(Debug, Deserialize)]
pub struct ContainerListConfig {
    #[serde(default)]
    pub id: String,
    #[serde(default)]
    pub image: Option<ContainerListImage>,
    #[serde(default, rename = "publishedPorts")]
    pub published_ports: Vec<ContainerListPort>,
    #[serde(default)]
    pub labels: Option<serde_json::Value>,
    #[serde(default, rename = "creationDate")]
    pub creation_date: Option<String>,
    /// Configured (not runtime) networks. The only hostname source while stopped.
    #[serde(default)]
    pub networks: Vec<ContainerConfigNetwork>,
}

#[derive(Debug, Deserialize)]
pub struct ContainerConfigNetwork {
    #[serde(default)]
    pub options: Option<ContainerConfigNetworkOptions>,
}

#[derive(Debug, Deserialize)]
pub struct ContainerConfigNetworkOptions {
    #[serde(default)]
    pub hostname: String,
}

#[derive(Debug, Deserialize)]
pub struct ContainerListImage {
    #[serde(default)]
    pub reference: String,
}

#[derive(Debug, Deserialize)]
pub struct ContainerListPort {
    #[serde(default, rename = "containerPort")]
    pub container_port: u16,
    #[serde(default, rename = "hostPort")]
    pub host_port: u16,
    /// 1.0.0 renamed `protocol` to `proto`.
    #[serde(default, rename = "proto", alias = "protocol")]
    pub protocol: String,
}

#[derive(Debug, Deserialize)]
pub struct ContainerListNetwork {
    #[serde(default)]
    pub network: String,
    #[serde(default)]
    pub hostname: String,
    #[serde(default, rename = "ipv4Address")]
    pub ipv4_address: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct Container {
    pub id: String,
    pub name: String,
    pub image: String,
    pub state: String,
    pub status: String,
    pub ports: String,
    pub created_at: String,
    pub project: String,
    pub hostname: String,
}

impl From<ContainerListEntry> for Container {
    fn from(entry: ContainerListEntry) -> Self {
        let state = entry.status.state().to_string();
        // 1.0.0 reports startedDate as an ISO-8601 string under `status`.
        let started_date = entry.status.started_date().map(str::to_string);
        // Runtime networks (1.0.0: under `status`, pre-1.0: top level).
        let runtime_hostname = entry
            .status
            .networks()
            .first()
            .or_else(|| entry.networks.first())
            .map(|n| n.hostname.clone());

        let config = match entry.configuration {
            Some(c) => c,
            None => ContainerListConfig {
                id: String::new(),
                image: None,
                published_ports: Vec::new(),
                labels: None,
                creation_date: None,
                networks: Vec::new(),
            },
        };
        let id = config.id.clone();
        let name = config.id;
        let image = config
            .image
            .map(|img| img.reference)
            .unwrap_or_default();

        // ponytail: no relative "Up 3h" — the ISO timestamp is already readable and
        // nothing renders this field today. Add a duration formatter if the UI wants one.
        let status = match (state.as_str(), started_date.as_deref()) {
            ("running", Some(t)) => format!("Up since {}", t),
            ("running", None) => "Up".to_string(),
            _ => state.clone(),
        };

        // Format ports like "0.0.0.0:8080->80/tcp"
        let ports = config
            .published_ports
            .iter()
            .map(|p| {
                let proto = if p.protocol.is_empty() {
                    "tcp"
                } else {
                    &p.protocol
                };
                format!("0.0.0.0:{}->{}/{}", p.host_port, p.container_port, proto)
            })
            .collect::<Vec<_>>()
            .join(", ");

        let created_at = config.creation_date.clone().unwrap_or_default();

        // Extract project name from labels
        let project = config
            .labels
            .as_ref()
            .and_then(|l| l.get("com.acd.project"))
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();

        // Runtime hostname when running, configured hostname when stopped.
        let hostname = runtime_hostname
            .filter(|h| !h.is_empty())
            .or_else(|| {
                config
                    .networks
                    .first()
                    .and_then(|n| n.options.as_ref())
                    .map(|o| o.hostname.clone())
            })
            .map(|h| h.trim_end_matches('.').to_string())
            .unwrap_or_default();

        Container {
            id,
            name,
            image,
            state,
            status,
            ports,
            created_at,
            project,
            hostname,
        }
    }
}

/// Raw JSON from `container image list --format json` (Apple Container 1.0.0).
/// Shape: { id, configuration: { name, creationDate, descriptor: {...} },
///          variants: [{ size, platform, ... }] }
/// Pre-1.0 had `reference` / `fullSize` / `descriptor` at the top level; both are
/// accepted so a downgraded CLI still parses.
#[derive(Debug, Deserialize)]
pub struct ImageListEntry {
    #[serde(default)]
    pub configuration: Option<ImageListConfig>,
    #[serde(default)]
    pub variants: Vec<ImageVariant>,
    // Pre-1.0 top-level fields.
    #[serde(default)]
    pub reference: String,
    #[serde(default, rename = "fullSize")]
    pub full_size: String,
    #[serde(default)]
    pub descriptor: Option<ImageDescriptor>,
}

#[derive(Debug, Deserialize)]
pub struct ImageListConfig {
    /// Image reference, e.g. "docker.io/library/node:24-alpine".
    #[serde(default)]
    pub name: String,
    #[serde(default, rename = "creationDate")]
    pub creation_date: Option<String>,
    #[serde(default)]
    pub descriptor: Option<ImageDescriptor>,
}

#[derive(Debug, Deserialize)]
pub struct ImageVariant {
    /// Unpacked size of this platform variant, in bytes.
    #[serde(default)]
    pub size: u64,
}

#[derive(Debug, Deserialize)]
pub struct ImageDescriptor {
    #[serde(default)]
    pub digest: String,
    #[serde(default)]
    pub size: u64,
    #[serde(default, rename = "mediaType")]
    pub media_type: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct Image {
    pub id: String,
    pub repository: String,
    pub tag: String,
    pub size: String,
    pub created_at: String,
    pub in_use: bool,
}

impl From<ImageListEntry> for Image {
    fn from(entry: ImageListEntry) -> Self {
        let config = entry.configuration;
        let reference = config
            .as_ref()
            .map(|c| c.name.clone())
            .filter(|n| !n.is_empty())
            .unwrap_or(entry.reference);

        // Parse "docker.io/library/node:24-alpine" → repository + tag
        let (repository, tag) = if let Some(idx) = reference.rfind(':') {
            let repo = &reference[..idx];
            let tag = &reference[idx + 1..];
            // Avoid splitting on the port part of a registry URL (e.g., localhost:5000/img)
            if tag.contains('/') {
                (reference.clone(), "latest".to_string())
            } else {
                (repo.to_string(), tag.to_string())
            }
        } else {
            (reference.clone(), "latest".to_string())
        };

        let descriptor = config
            .as_ref()
            .and_then(|c| c.descriptor.as_ref())
            .or(entry.descriptor.as_ref());

        let id = descriptor
            .map(|d| {
                d.digest
                    .strip_prefix("sha256:")
                    .unwrap_or(&d.digest)
                    .chars()
                    .take(12)
                    .collect::<String>()
            })
            .unwrap_or_default();

        // 1.0.0 dropped `fullSize`; the unpacked size is the sum of the variants.
        let variant_bytes: u64 = entry.variants.iter().map(|v| v.size).sum();
        let size = if variant_bytes > 0 {
            format_bytes(variant_bytes)
        } else {
            entry.full_size
        };

        let created_at = config
            .and_then(|c| c.creation_date)
            .unwrap_or_default();

        Image {
            id,
            repository,
            tag,
            size,
            created_at,
            in_use: false,
        }
    }
}

#[derive(Debug, Serialize, Clone)]
pub struct SystemStatus {
    pub running: bool,
    pub version: String,
}

impl SystemStatus {
    pub fn stopped() -> Self {
        SystemStatus {
            running: false,
            version: String::new(),
        }
    }
}

#[derive(Debug, Serialize, Clone)]
pub struct ResourceSettings {
    pub container_cpus: String,
    pub container_memory: String,
    pub build_cpus: String,
    pub build_memory: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct HostInfo {
    pub cpus: u32,
    pub memory_gib: f64,
}

/// Apple Container `volume list --format json` entry (1.0.0).
/// Shape: { id, configuration: { name, driver, format, source, sizeInBytes,
///          creationDate, labels, options } }
/// Pre-1.0 had these flat at the top level; both layouts are accepted.
#[derive(Debug, Deserialize)]
pub struct VolumeListEntry {
    #[serde(default)]
    pub configuration: Option<VolumeConfig>,
    #[serde(flatten)]
    pub legacy: VolumeConfig,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct VolumeConfig {
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub driver: String,
    #[serde(default)]
    pub format: String,
    #[serde(default)]
    pub source: String,
    #[serde(default)]
    pub size_in_bytes: u64,
    /// ISO-8601 in 1.0.0 (`creationDate`); pre-1.0 sent `createdAt`.
    #[serde(default, alias = "createdAt")]
    pub creation_date: Option<String>,
    #[serde(default)]
    pub labels: std::collections::HashMap<String, String>,
}

#[derive(Debug, Serialize, Clone)]
pub struct Volume {
    pub name: String,
    pub driver: String,
    pub format: String,
    pub source: String,
    pub size: String,
    pub created_at: String,
    pub labels: std::collections::HashMap<String, String>,
}

impl From<VolumeListEntry> for Volume {
    fn from(entry: VolumeListEntry) -> Self {
        let config = match entry.configuration {
            Some(c) if !c.name.is_empty() => c,
            _ => entry.legacy,
        };
        Volume {
            size: format_bytes(config.size_in_bytes),
            name: config.name,
            driver: config.driver,
            format: config.format,
            source: config.source,
            created_at: config.creation_date.unwrap_or_default(),
            labels: config.labels,
        }
    }
}

fn format_bytes(bytes: u64) -> String {
    const KB: u64 = 1024;
    const MB: u64 = KB * 1024;
    const GB: u64 = MB * 1024;
    const TB: u64 = GB * 1024;
    if bytes >= TB {
        format!("{:.1} TB", bytes as f64 / TB as f64)
    } else if bytes >= GB {
        format!("{:.1} GB", bytes as f64 / GB as f64)
    } else if bytes >= MB {
        format!("{:.1} MB", bytes as f64 / MB as f64)
    } else if bytes >= KB {
        format!("{:.1} KB", bytes as f64 / KB as f64)
    } else {
        format!("{} B", bytes)
    }
}

/// Apple Container `network list --format json` entry (1.0.0).
/// Shape: { id, configuration: { name, mode, plugin, labels, options },
///          status: { ipv4Subnet, ipv4Gateway, ipv6Subnet } }
/// Pre-1.0 used `config` (with `pluginInfo`) plus a top-level `state`; both accepted.
#[derive(Debug, Deserialize)]
pub struct NetworkListEntry {
    pub id: String,
    #[serde(default)]
    pub state: String,
    #[serde(default, alias = "config")]
    pub configuration: Option<NetworkConfig>,
    #[serde(default)]
    pub status: Option<NetworkStatus>,
}

#[derive(Debug, Deserialize, Clone, Default)]
pub struct NetworkConfig {
    #[serde(default)]
    pub mode: String,
    /// 1.0.0 reports the plugin as a plain string; pre-1.0 nested it in `pluginInfo`.
    #[serde(default)]
    pub plugin: String,
    #[serde(default, rename = "pluginInfo")]
    pub plugin_info: Option<NetworkPluginInfo>,
    #[serde(default)]
    pub labels: Option<serde_json::Value>,
}

#[derive(Debug, Deserialize, Clone)]
pub struct NetworkPluginInfo {
    #[serde(default)]
    pub plugin: String,
}

#[derive(Debug, Deserialize, Clone, Default)]
#[serde(rename_all = "camelCase")]
pub struct NetworkStatus {
    #[serde(default)]
    pub ipv4_subnet: String,
    #[serde(default)]
    pub ipv6_subnet: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct Network {
    pub id: String,
    pub name: String,
    pub driver: String,
    pub scope: String,
    pub ipv6: bool,
    pub internal: bool,
    pub labels: String,
}

impl From<NetworkListEntry> for Network {
    fn from(entry: NetworkListEntry) -> Self {
        let config = entry.configuration.unwrap_or_default();
        let status = entry.status.unwrap_or_default();

        let driver = if !config.plugin.is_empty() {
            config.plugin.clone()
        } else {
            config
                .plugin_info
                .map(|p| p.plugin)
                .filter(|p| !p.is_empty())
                .unwrap_or_else(|| config.mode.clone())
        };

        // 1.0.0 dropped `state`; the subnet is what the CLI table shows instead.
        let scope = if !status.ipv4_subnet.is_empty() {
            status.ipv4_subnet.clone()
        } else {
            entry.state
        };

        let labels = config
            .labels
            .map(|l| l.to_string())
            .unwrap_or_default();

        Network {
            id: entry.id.clone(),
            name: entry.id,
            driver,
            scope,
            ipv6: !status.ipv6_subnet.is_empty(),
            internal: false,
            labels,
        }
    }
}

#[derive(Debug, Serialize, Clone)]
pub struct ContainerDetail {
    pub id: String,
    pub name: String,
    pub image: String,
    pub state: String,
    pub status: String,
    pub created: String,
    pub platform: String,
    pub env_vars: Vec<String>,
    pub ports: Vec<PortBinding>,
    pub mounts: Vec<MountInfo>,
    pub networks: Vec<NetworkInfo>,
    pub cmd: String,
    pub entrypoint: String,
    pub hostname: String,
    pub working_dir: String,
    pub user: String,
    pub labels: Vec<LabelEntry>,
    pub restart_policy: String,
    pub pid: Option<u64>,
    pub raw_json: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct LabelEntry {
    pub key: String,
    pub value: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct PortBinding {
    pub container_port: String,
    pub host_port: String,
    pub protocol: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct MountInfo {
    pub mount_type: String,
    pub source: String,
    pub destination: String,
    pub mode: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct NetworkInfo {
    pub name: String,
    pub hostname: String,
    pub ip_address: String,
    pub gateway: String,
    pub mac_address: String,
}

#[derive(Debug, Serialize, Clone)]
pub struct ContainerStats {
    pub cpu_percent: String,
    pub memory_usage: String,
    pub memory_limit: String,
    pub memory_percent: String,
    pub net_io: String,
    pub block_io: String,
    pub pids: String,
}

// Service definition for multi-container projects
#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct Service {
    pub id: String,
    pub name: String,
    /// Marks the default service, which is always created with a project
    /// and cannot be removed. Persisted so that the identity survives
    /// user renames of the service.
    #[serde(default)]
    pub is_default: bool,
    #[serde(default)]
    pub image: Option<String>,
    #[serde(default)]
    pub dockerfile: Option<String>,
    #[serde(default)]
    pub ports: Vec<String>,
    #[serde(default)]
    pub volumes: Option<Vec<VolumeMount>>,
    #[serde(default)]
    pub working_dir: Option<String>,
    #[serde(default)]
    pub startup_command: Option<String>,
    #[serde(default)]
    pub remote_debug: Option<bool>,
    #[serde(default)]
    pub debug_port: Option<u16>,
    #[serde(default)]
    pub env_vars: Vec<EnvVarEntry>,
    #[serde(default)]
    pub env_binding: ProjectEnvBinding,
    #[serde(default)]
    pub network: Option<String>,
    #[serde(default)]
    pub restart: Option<String>,  // "no" | "always" | "on-failure" | "unless-stopped"
    #[serde(default)]
    pub depends_on: Vec<String>,
    #[serde(default)]
    pub cpus: Option<String>,
    #[serde(default)]
    pub memory: Option<String>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ServiceStatus {
    pub service_id: String,
    pub service_name: String,
    pub status: String, // "running" | "stopped" | "not_created"
    pub container_id: Option<String>,
}

// Project-level network/volume definitions (created on project_up)
#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ProjectNetwork {
    pub name: String,
    #[serde(default)]
    pub driver: Option<String>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct NamedVolume {
    pub name: String,
    #[serde(default)]
    pub driver: Option<String>,
}

// Volume mount for project containers
#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct VolumeMount {
    pub mount_type: String, // "bind" | "volume"
    pub source: String,
    pub target: String,
    #[serde(default)]
    pub readonly: bool,
}

// Project Execution types

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct EnvVarEntry {
    pub key: String,
    pub value: String,
    pub source: String, // "manual" | "dotenv" | "command" | "api" | "infisical"
    #[serde(default)]
    pub secret: bool,
    #[serde(default = "default_profile")]
    pub profile: String,
}

fn default_profile() -> String {
    "default".to_string()
}

// ─── Global Environment Store ────────────────────────────────────────────────

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct GlobalEnvVar {
    pub key: String,
    pub value: String,
    pub source: String, // "manual" | "dotenv" | "infisical"
    pub secret: bool,
    #[serde(default)]
    pub source_file: Option<String>, // path for dotenv, project_id for infisical
    #[serde(default = "default_true")]
    pub enabled: bool, // active when there are key conflicts across sources
}

fn default_true() -> bool {
    true
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct EnvProfile {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub env_vars: Vec<GlobalEnvVar>,
    #[serde(default)]
    pub infisical_config: Option<InfisicalConfig>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct EnvStoreConfig {
    #[serde(default)]
    pub profiles: Vec<EnvProfile>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ProjectEnvBinding {
    #[serde(default)]
    pub profile_id: Option<String>,
    #[serde(default = "default_true")]
    pub select_all: bool,
    #[serde(default)]
    pub selected_keys: Vec<String>,   // used when select_all = false
    #[serde(default)]
    pub excluded_keys: Vec<String>,   // used when select_all = true
}

impl Default for ProjectEnvBinding {
    fn default() -> Self {
        ProjectEnvBinding {
            profile_id: None,
            select_all: true,
            selected_keys: Vec::new(),
            excluded_keys: Vec::new(),
        }
    }
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct InfisicalConfig {
    pub project_id: String,
    pub environment: String,
    #[serde(default = "default_secret_path")]
    pub secret_path: String,
    #[serde(default)]
    pub auto_sync: bool,
    #[serde(default)]
    pub profile_mapping: std::collections::HashMap<String, String>,
    #[serde(default)]
    pub token: Option<String>,
}

fn default_secret_path() -> String {
    "/".to_string()
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct Project {
    pub id: String,
    pub name: String,
    pub workspace_path: String,
    pub project_type: String, // "dockerfile" | "devcontainer"
    #[serde(default)]
    pub env_vars: Vec<EnvVarEntry>,
    #[serde(default)]
    pub dotenv_path: Option<String>,
    #[serde(default)]
    pub remote_debug: bool,
    #[serde(default = "default_debug_port")]
    pub debug_port: u16,
    #[serde(default)]
    pub dockerfile: Option<String>,
    #[serde(default)]
    pub env_command: Option<String>,
    #[serde(default)]
    pub ports: Vec<String>,
    #[serde(default)]
    pub startup_command: Option<String>,
    #[serde(default = "default_profile")]
    pub active_profile: String,
    #[serde(default = "default_profiles")]
    pub profiles: Vec<String>,
    #[serde(default)]
    pub infisical_config: Option<InfisicalConfig>,
    #[serde(default)]
    pub env_binding: ProjectEnvBinding,
    #[serde(default)]
    pub domain: Option<String>,
    #[serde(default)]
    pub dns_domain: Option<String>,
    #[serde(default)]
    pub dns_hostname: Option<String>,
    #[serde(default)]
    pub image: Option<String>,
    #[serde(default)]
    pub network: Option<String>,
    #[serde(default)]
    pub init_commands: Vec<String>,
    #[serde(default)]
    pub volumes: Vec<VolumeMount>,
    #[serde(default)]
    pub working_dir: Option<String>,
    #[serde(default)]
    pub cpus: Option<String>,
    #[serde(default)]
    pub memory: Option<String>,
    #[serde(default)]
    pub services: Vec<Service>,
    #[serde(default, alias = "compose_networks")]
    pub project_networks: Vec<ProjectNetwork>,
    #[serde(default, alias = "compose_volumes")]
    pub named_volumes: Vec<NamedVolume>,
}

fn default_debug_port() -> u16 {
    9229
}

fn default_profiles() -> Vec<String> {
    vec!["default".to_string()]
}

#[derive(Debug, Serialize, Clone)]
pub struct ProjectWithStatus {
    pub id: String,
    pub name: String,
    pub workspace_path: String,
    pub project_type: String,
    pub env_vars: Vec<EnvVarEntry>,
    pub dotenv_path: Option<String>,
    pub remote_debug: bool,
    pub debug_port: u16,
    pub dockerfile: Option<String>,
    pub env_command: Option<String>,
    pub ports: Vec<String>,
    pub startup_command: Option<String>,
    pub active_profile: String,
    pub profiles: Vec<String>,
    pub infisical_config: Option<InfisicalConfig>,
    pub env_binding: ProjectEnvBinding,
    pub domain: Option<String>,
    pub dns_domain: Option<String>,
    pub dns_hostname: Option<String>,
    pub image: Option<String>,
    pub network: Option<String>,
    pub init_commands: Vec<String>,
    pub volumes: Vec<VolumeMount>,
    pub working_dir: Option<String>,
    pub cpus: Option<String>,
    pub memory: Option<String>,
    pub services: Vec<Service>,
    pub project_networks: Vec<ProjectNetwork>,
    pub named_volumes: Vec<NamedVolume>,
    pub service_statuses: Vec<ServiceStatus>,
    pub status: String,
    pub container_ids: Vec<String>,
}

impl Project {
    pub fn with_status(
        self,
        status: String,
        container_ids: Vec<String>,
        service_statuses: Vec<ServiceStatus>,
    ) -> ProjectWithStatus {
        ProjectWithStatus {
            id: self.id,
            name: self.name,
            workspace_path: self.workspace_path,
            project_type: self.project_type,
            env_vars: self.env_vars,
            dotenv_path: self.dotenv_path,
            remote_debug: self.remote_debug,
            debug_port: self.debug_port,
            dockerfile: self.dockerfile,
            env_command: self.env_command,
            ports: self.ports,
            startup_command: self.startup_command,
            active_profile: self.active_profile,
            profiles: self.profiles,
            infisical_config: self.infisical_config,
            env_binding: self.env_binding,
            domain: self.domain,
            dns_domain: self.dns_domain,
            dns_hostname: self.dns_hostname,
            image: self.image,
            network: self.network,
            init_commands: self.init_commands,
            volumes: self.volumes,
            working_dir: self.working_dir,
            cpus: self.cpus,
            memory: self.memory,
            services: self.services,
            project_networks: self.project_networks,
            named_volumes: self.named_volumes,
            service_statuses,
            status,
            container_ids,
        }
    }
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ProjectsConfig {
    pub projects: Vec<Project>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct AppSettings {
    #[serde(default = "default_terminal")]
    pub terminal: String,
    #[serde(default = "default_shell")]
    pub shell: String,
}

fn default_terminal() -> String {
    if cfg!(target_os = "macos") {
        "Terminal.app".to_string()
    } else {
        "xterm".to_string()
    }
}

fn default_shell() -> String {
    "/bin/sh".to_string()
}

impl Default for AppSettings {
    fn default() -> Self {
        AppSettings {
            terminal: default_terminal(),
            shell: default_shell(),
        }
    }
}

#[derive(Debug, Serialize, Clone)]
pub struct ProjectTypeDetection {
    pub has_dockerfile: bool,
    pub dockerfiles: Vec<String>,
    pub dotenv_files: Vec<String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Real `container list -a --format json` output from Apple Container 1.0.0.
    const LIST_1_0_0: &str = r#"[{"id":"schema-registry","status":{"networks":[{"hostname":"schema-registry.ddocdoc.local.","ipv4Address":"192.168.64.2/24","network":"default"}],"startedDate":"2026-08-19T06:18:09Z","state":"running"},"configuration":{"id":"schema-registry","image":{"reference":"docker.io/confluentinc/cp-schema-registry:7.8.0"},"publishedPorts":[{"containerPort":8081,"hostPort":8081,"proto":"tcp"}],"labels":{"com.acd.project":"ddocdoc-local-machine"},"creationDate":"2026-08-19T06:18:08Z","networks":[{"network":"default","options":{"hostname":"schema-registry.ddocdoc.local.","mtu":1280}}]}}]"#;

    /// Stopped container: `status.networks` is empty, so the hostname must come
    /// from `configuration.networks[].options`.
    const LIST_STOPPED: &str = r#"[{"id":"redis","status":{"networks":[],"state":"stopped"},"configuration":{"id":"redis","image":{"reference":"docker.io/library/redis:7"},"publishedPorts":[],"labels":{},"creationDate":"2026-04-15T01:11:31Z","networks":[{"network":"default","options":{"hostname":"redis.ddocdoc.local."}}]}}]"#;

    /// Pre-1.0 layout: `status` is a bare string, `networks` sits at the top level.
    const LIST_LEGACY: &str = r#"[{"status":"running","startedDate":0.0,"configuration":{"id":"legacy","image":{"reference":"alpine:3.22"},"publishedPorts":[{"containerPort":80,"hostPort":8080,"protocol":"udp"}]},"networks":[{"network":"default","hostname":"legacy.test.","ipv4Address":"10.0.0.2/24"}]}]"#;

    const IMAGE_1_0_0: &str = r#"[{"id":"3f7b939115cd","configuration":{"name":"docker.io/apache/kafka:4.0.0","creationDate":"2025-03-14T08:43:09Z","descriptor":{"digest":"sha256:3f7b939115cdaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","mediaType":"application/vnd.oci.image.index.v1+json","size":1609}},"variants":[{"size":216397265,"digest":"sha256:abc"}]}]"#;

    const VOLUME_1_0_0: &str = r#"[{"id":"service_mongo","configuration":{"creationDate":"2026-04-21T05:15:28Z","driver":"local","format":"ext4","labels":{},"name":"service_mongo","options":{},"sizeInBytes":1073741824,"source":"/tmp/volume.img"}}]"#;

    const NETWORK_1_0_0: &str = r#"[{"id":"default","configuration":{"creationDate":"2026-04-14T09:19:28Z","labels":{"com.apple.container.resource.role":"builtin"},"mode":"nat","name":"default","options":{"variant":"reserved"},"plugin":"container-network-vmnet"},"status":{"ipv4Gateway":"192.168.64.1","ipv4Subnet":"192.168.64.0/24","ipv6Subnet":"fd4a:cbb0:4726:2266::/64"}}]"#;

    fn parse<T: serde::de::DeserializeOwned>(json: &str) -> Vec<T> {
        serde_json::from_str(json).expect("fixture must deserialize")
    }

    #[test]
    fn parses_container_list_1_0_0() {
        let c: Container = parse::<ContainerListEntry>(LIST_1_0_0)
            .pop()
            .unwrap()
            .into();
        assert_eq!(c.id, "schema-registry");
        assert_eq!(c.image, "docker.io/confluentinc/cp-schema-registry:7.8.0");
        assert_eq!(c.state, "running");
        assert_eq!(c.status, "Up since 2026-08-19T06:18:09Z");
        // `proto` (1.0.0 spelling) must still reach the port string.
        assert_eq!(c.ports, "0.0.0.0:8081->8081/tcp");
        assert_eq!(c.project, "ddocdoc-local-machine");
        assert_eq!(c.hostname, "schema-registry.ddocdoc.local");
        assert_eq!(c.created_at, "2026-08-19T06:18:08Z");
    }

    #[test]
    fn falls_back_to_configured_hostname_when_stopped() {
        let c: Container = parse::<ContainerListEntry>(LIST_STOPPED)
            .pop()
            .unwrap()
            .into();
        assert_eq!(c.state, "stopped");
        assert_eq!(c.status, "stopped");
        assert_eq!(c.hostname, "redis.ddocdoc.local");
        assert_eq!(c.ports, "");
    }

    #[test]
    fn still_parses_pre_1_0_container_list() {
        let c: Container = parse::<ContainerListEntry>(LIST_LEGACY)
            .pop()
            .unwrap()
            .into();
        assert_eq!(c.state, "running");
        assert_eq!(c.hostname, "legacy.test");
        assert_eq!(c.ports, "0.0.0.0:8080->80/udp");
    }

    #[test]
    fn parses_image_list_1_0_0() {
        let i: Image = parse::<ImageListEntry>(IMAGE_1_0_0).pop().unwrap().into();
        assert_eq!(i.repository, "docker.io/apache/kafka");
        assert_eq!(i.tag, "4.0.0");
        assert_eq!(i.id, "3f7b939115cd");
        // fullSize is gone in 1.0.0; size is summed from the variants.
        assert_eq!(i.size, "206.4 MB");
        assert_eq!(i.created_at, "2025-03-14T08:43:09Z");
    }

    #[test]
    fn parses_volume_list_1_0_0() {
        let v: Volume = parse::<VolumeListEntry>(VOLUME_1_0_0).pop().unwrap().into();
        assert_eq!(v.name, "service_mongo");
        assert_eq!(v.driver, "local");
        assert_eq!(v.format, "ext4");
        assert_eq!(v.size, "1.0 GB");
        assert_eq!(v.created_at, "2026-04-21T05:15:28Z");
    }

    #[test]
    fn parses_network_list_1_0_0() {
        let n: Network = parse::<NetworkListEntry>(NETWORK_1_0_0).pop().unwrap().into();
        assert_eq!(n.name, "default");
        // `plugin` is a plain string in 1.0.0, no longer nested in `pluginInfo`.
        assert_eq!(n.driver, "container-network-vmnet");
        assert_eq!(n.scope, "192.168.64.0/24");
        assert!(n.ipv6);
    }
}
