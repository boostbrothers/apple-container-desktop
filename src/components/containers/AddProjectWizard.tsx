import { useState } from "react";
import { open } from "@tauri-apps/plugin-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { Sheet } from "@/components/ui/sheet";
import { FolderOpen, Check } from "lucide-react";
import { api } from "../../lib/tauri";
import { useAddProject } from "../../hooks/useProjects";
import type { ProjectTypeDetection } from "../../types";

interface AddProjectWizardProps {
  open: boolean;
  onClose: () => void;
}

export function AddProjectWizard({ open: sheetOpen, onClose }: AddProjectWizardProps) {
  const addProject = useAddProject();
  const [step, setStep] = useState<"select" | "configure">("select");
  const [workspacePath, setWorkspacePath] = useState("");
  const [detection, setDetection] = useState<ProjectTypeDetection | null>(null);
  const [name, setName] = useState("");
  const [dockerfile, setDockerfile] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [detecting, setDetecting] = useState(false);

  const handleSelectFolder = async () => {
    const selected = await open({ directory: true, multiple: false });
    if (!selected) return;

    const path = typeof selected === "string" ? selected : selected[0];
    if (!path) return;

    setWorkspacePath(path);
    setDetecting(true);
    setError(null);

    try {
      const result = await api.detectProjectType(path);
      setDetection(result);

      // Auto-set name from folder
      const folderName = path.split("/").pop() || "project";
      setName(folderName);

      // Auto-select dockerfile if one is present; otherwise leave it empty.
      if (result.has_dockerfile) {
        setDockerfile(result.dockerfiles[0] || "Dockerfile");
      } else {
        setDockerfile("");
      }

      setStep("configure");
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setDetecting(false);
    }
  };

  const handleAdd = () => {
    setError(null);
    addProject.mutate(
      {
        name,
        workspacePath,
        dockerfile: dockerfile || undefined,
      },
      {
        onSuccess: () => onClose(),
        onError: (err) => {
          setError(err instanceof Error ? err.message : String(err));
        },
      }
    );
  };

  const footer =
    step === "configure" && detection ? (
      <>
        <Button variant="outline" onClick={onClose}>
          Cancel
        </Button>
        <Button onClick={handleAdd} disabled={addProject.isPending || !name}>
          {addProject.isPending ? "Adding…" : "Add Project"}
        </Button>
      </>
    ) : undefined;

  return (
    <Sheet
      open={sheetOpen}
      onOpenChange={(o) => { if (!o) onClose(); }}
      title="Add Project"
      footer={footer}
    >
      {step === "select" && (
        <div className="space-y-3">
          <Button
            variant="outline"
            onClick={handleSelectFolder}
            disabled={detecting}
            className="w-full justify-start"
          >
            <FolderOpen className="h-4 w-4 mr-2" />
            {detecting ? "Detecting project type..." : "Select Project Folder"}
          </Button>
          {error && <p className="text-xs text-destructive">{error}</p>}
        </div>
      )}

      {step === "configure" && detection && (
        <div className="space-y-4">
          <div className="rounded-md bg-muted/30 px-3 py-2">
            <div className="text-xs text-muted-foreground mb-1">Path</div>
            <div className="text-sm truncate">{workspacePath}</div>
          </div>

          <div className="flex gap-2 flex-wrap">
            {detection.has_dockerfile ? (
              <Badge variant="outline" className="text-xs bg-blue-500/10 text-blue-400 border-blue-500/20">
                <Check className="h-3 w-3 mr-1" /> Dockerfile detected
              </Badge>
            ) : (
              <Badge variant="outline" className="text-xs">
                No Dockerfile — empty default service
              </Badge>
            )}
            {detection.dotenv_files.length > 0 && (
              <Badge variant="outline" className="text-xs">
                <Check className="h-3 w-3 mr-1" /> {detection.dotenv_files.length} .env
              </Badge>
            )}
          </div>

          <div>
            <label className="text-xs text-muted-foreground block mb-1">
              Project Name
            </label>
            <Input
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="my-project"
            />
          </div>

          {detection.has_dockerfile && detection.dockerfiles.length > 1 && (
            <div>
              <label className="text-xs text-muted-foreground block mb-1">
                Dockerfile
              </label>
              <div className="flex gap-1 flex-wrap">
                {detection.dockerfiles.map((f) => (
                  <Button
                    key={f}
                    variant={dockerfile === f ? "default" : "outline"}
                    size="sm"
                    onClick={() => setDockerfile(f)}
                  >
                    {f}
                  </Button>
                ))}
              </div>
            </div>
          )}

          {detection.dotenv_files.length > 0 && (
            <div className="rounded-md bg-muted/30 px-3 py-2">
              <div className="text-[10px] uppercase text-muted-foreground mb-1">
                Detected .env files
              </div>
              <div className="text-xs">
                {detection.dotenv_files.join(", ")}
              </div>
              <div className="text-[10px] text-muted-foreground mt-1">
                Configure in project settings after adding.
              </div>
            </div>
          )}

          <p className="text-[10px] text-muted-foreground">
            {detection.has_dockerfile
              ? "A default service will be created using the selected Dockerfile."
              : "A default service will be created with an empty image source — configure it later from the service tab."}
          </p>

          {error && <p className="text-xs text-destructive">{error}</p>}
        </div>
      )}
    </Sheet>
  );
}
