import React, { useEffect, useMemo, useState } from 'react';
import {
  AlertTriangle,
  Bot,
  BrainCircuit,
  Circle,
  Copy,
  Download,
  ExternalLink,
  Hand,
  LayoutDashboard,
  Loader2,
  Lock,
  PlayCircle,
  Power,
  Radio,
  RotateCcw,
  ShieldAlert,
  Terminal,
  Wifi,
  X,
  Zap,
} from 'lucide-react';

type RuntimeMode = 'simulation' | 'real';
type RuntimeState = 'idle' | 'starting' | 'running' | 'stopping' | 'error';
type SafetyState = 'normal' | 'emergency_halted';

interface ProjectSummary {
  id: string;
  name: string;
  robot_model: string;
  end_effector: string;
  status: RuntimeState;
  last_run?: string | null;
}

interface WorkflowButton {
  label: string;
  action: string;
  requires_running: boolean;
  allowed_modes: RuntimeMode[];
}

interface Manifest {
  project: {
    name: string;
    description: string;
    robot_model: string;
    end_effector: string;
  };
  hardware: Array<{ id: string; ip: string; label: string }>;
  topics: Array<{ topic: string; display_type: string; timeout_sec: number }>;
  workflow_buttons: WorkflowButton[];
  runtime?: {
    foxglove?: {
      enabled: boolean;
      auto_open: boolean;
      port: number;
    };
  };
  safety?: {
    requires_real_mode_confirmation: boolean;
    emergency_halt_command?: string | null;
  };
}

interface ProcessInfo {
  role: string;
  pid?: number | null;
  state: string;
  restart_count: number;
}

interface RuntimeStatus {
  project_id?: string;
  mode?: RuntimeMode;
  state: RuntimeState;
  safety_state?: SafetyState;
  processes?: ProcessInfo[];
  error_message?: string | null;
  started_at?: string | null;
  bridge_status?: string | null;
  message?: string;
}

interface LogEntry {
  timestamp?: string;
  role?: string;
  stream?: string;
  line?: string;
  level?: string;
  process?: string;
  message?: string;
}

function resolveApiBase(): string {
  const isDev = import.meta.env.DEV;
  if (isDev) {
    const envBase = (import.meta as unknown as { env?: Record<string, string> }).env?.VITE_API_BASE;
    return envBase ?? 'http://localhost:8000';
  }
  // When built and served from FastAPI, always use the current origin
  return window.location.origin;
}

const API_BASE = resolveApiBase();

async function api<T>(path: string, init?: RequestInit): Promise<T> {
  const response = await fetch(`${API_BASE}${path}`, {
    headers: { 'Content-Type': 'application/json', ...(init?.headers ?? {}) },
    ...init,
  });
  if (!response.ok) {
    const body = await response.json().catch(() => ({ detail: response.statusText }));
    throw new Error(body.detail ?? response.statusText);
  }
  return response.json();
}

function websocketUrl(path: string) {
  const base = new URL(API_BASE);
  base.protocol = base.protocol === 'https:' ? 'wss:' : 'ws:';
  base.pathname = path;
  base.search = '';
  return base.toString();
}

export default function App() {
  const [projects, setProjects] = useState<ProjectSummary[]>([]);
  const [selectedProjectId, setSelectedProjectId] = useState('');
  const [manifest, setManifest] = useState<Manifest | null>(null);
  const [mode, setMode] = useState<RuntimeMode>('simulation');
  const [runtime, setRuntime] = useState<RuntimeStatus>({ state: 'idle' });
  const [logs, setLogs] = useState<LogEntry[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [realConfirmOpen, setRealConfirmOpen] = useState(false);
  const [deferredPrompt, setDeferredPrompt] = useState<any>(null);

  useEffect(() => {
    const handleBeforeInstallPrompt = (e: Event) => {
      e.preventDefault();
      setDeferredPrompt(e);
    };
    window.addEventListener('beforeinstallprompt', handleBeforeInstallPrompt);
    return () => window.removeEventListener('beforeinstallprompt', handleBeforeInstallPrompt);
  }, []);

  const selectedProject = useMemo(
    () => projects.find((project) => project.id === selectedProjectId) ?? null,
    [projects, selectedProjectId],
  );

  const runtimeActive = runtime.state === 'running' || runtime.state === 'starting';
  const canStart = selectedProjectId && !runtimeActive && runtime.state !== 'stopping';
  const canStop = runtime.project_id && runtime.state !== 'idle' && runtime.state !== 'stopping';
  const workflows = manifest?.workflow_buttons ?? [];

  useEffect(() => {
    refreshProjects();
    refreshRuntime();
    api<LogEntry[]>('/runtime/logs?count=150')
      .then(setLogs)
      .catch(() => undefined);
  }, []);

  useEffect(() => {
    if (!selectedProjectId) {
      setManifest(null);
      return;
    }
    api<Manifest>(`/projects/${selectedProjectId}/manifest`)
      .then(setManifest)
      .catch((err) => setError(err.message));
  }, [selectedProjectId]);

  useEffect(() => {
    const statusSocket = new WebSocket(websocketUrl('/ws/status'));
    statusSocket.onmessage = (event) => {
      const next = JSON.parse(event.data);
      setRuntime({ state: 'idle', ...next });
    };

    const logSocket = new WebSocket(websocketUrl('/ws/logs'));
    logSocket.onopen = () => logSocket.send('ready');
    logSocket.onmessage = (event) => {
      const entry = JSON.parse(event.data);
      setLogs((current) => [...current.slice(-399), entry]);
    };

    return () => {
      statusSocket.close();
      logSocket.close();
    };
  }, []);

  async function refreshProjects() {
    const next = await api<ProjectSummary[]>('/projects');
    setProjects(next);
    setSelectedProjectId((current) => current || next[0]?.id || '');
  }

  async function refreshRuntime() {
    const next = await api<RuntimeStatus>('/runtime/status');
    setRuntime({ state: 'idle', ...next });
  }

  async function startProject(confirmedRealMode = false) {
    if (!selectedProjectId) return;
    if (mode === 'real' && !confirmedRealMode) {
      setRealConfirmOpen(true);
      return;
    }
    await runBusy('start', async () => {
      const next = await api<RuntimeStatus>('/runtime/start', {
        method: 'POST',
        body: JSON.stringify({
          project_id: selectedProjectId,
          mode,
          confirmed_real_mode: confirmedRealMode,
        }),
      });
      setRuntime(next);
      await refreshProjects();
      if (manifest?.runtime?.foxglove?.auto_open) {
        openFoxglove();
      }
    });
  }

  async function stopRuntime(command: 'shutdown_runtime' | 'kill_simulation' = 'shutdown_runtime') {
    await runBusy(command, async () => {
      const next = await api<RuntimeStatus>('/runtime/command', {
        method: 'POST',
        body: JSON.stringify({ command, project_id: runtime.project_id }),
      });
      setRuntime(next);
      await refreshProjects();
    });
  }

  async function restartRuntime() {
    await runBusy('restart_runtime', async () => {
      const next = await api<RuntimeStatus>('/runtime/command', {
        method: 'POST',
        body: JSON.stringify({ command: 'restart_runtime', project_id: runtime.project_id }),
      });
      setRuntime(next);
      await refreshProjects();
    });
  }

  async function emergencyHalt() {
    await runBusy('emergency_halt', async () => {
      const next = await api<RuntimeStatus>('/runtime/command', {
        method: 'POST',
        body: JSON.stringify({ command: 'emergency_halt', project_id: runtime.project_id }),
      });
      setRuntime(next);
    });
  }

  async function executeWorkflow(label: string) {
    await runBusy(`workflow:${label}`, async () => {
      await api(`/workflow/${encodeURIComponent(label)}/execute`, { method: 'POST' });
    });
  }

  async function openFoxglove() {
    await runBusy('foxglove', async () => {
      const viewer = await api<{ url: string; direct_url?: string }>('/simulation/viewer');
      window.open(viewer.direct_url ?? viewer.url, '_blank', 'noopener,noreferrer');
    });
  }

  async function installPWA() {
    if (!deferredPrompt) return;
    deferredPrompt.prompt();
    const { outcome } = await deferredPrompt.userChoice;
    if (outcome === 'accepted') {
      setDeferredPrompt(null);
    }
  }

  async function runBusy(label: string, fn: () => Promise<void>) {
    setBusy(label);
    setError(null);
    try {
      await fn();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(null);
    }
  }

  return (
    <div className="flex h-screen w-full overflow-hidden bg-surface-dim font-sans text-on-surface">
      <aside className="hidden w-72 flex-col border-r border-outline-variant bg-surface-lowest md:flex">
        <div className="border-b border-outline-variant p-6">
          <div className="text-[22px] font-bold uppercase text-primary">RoboPlatform</div>
          <div className="label-caps mt-2 flex items-center gap-2">
            <StatusDot state={runtime.state} />
            Runtime: {runtime.state}
          </div>
        </div>

        <nav className="flex-1 overflow-y-auto p-3">
          <div className="label-caps px-3 pb-2">Registered Projects</div>
          <div className="space-y-2">
            {projects.map((project) => (
              <button
                key={project.id}
                onClick={() => setSelectedProjectId(project.id)}
                className={`w-full border p-4 text-left transition-colors ${
                  selectedProjectId === project.id
                    ? 'border-primary bg-primary-container text-on-surface'
                    : 'border-outline-variant bg-surface-low hover:bg-surface-high'
                }`}
              >
                <div className="flex items-center justify-between gap-3">
                  <div className="font-bold">{project.name}</div>
                  <StatusDot state={project.status} />
                </div>
                <div className="label-caps mt-2">{project.robot_model || 'Robot model unset'}</div>
                <div className="mt-1 text-[12px] text-on-surface-variant">{project.id}</div>
              </button>
            ))}
          </div>
        </nav>

        <div className="border-t border-outline-variant p-4">
          <button
            disabled={!canStop || busy !== null}
            onClick={() => stopRuntime('shutdown_runtime')}
            className="flex h-12 w-full items-center justify-center gap-2 border border-outline px-4 font-bold uppercase disabled:cursor-not-allowed disabled:opacity-40 hover:bg-surface-variant"
          >
            <Power size={16} />
            Shutdown Runtime
          </button>
        </div>
      </aside>

      <main className="flex min-w-0 flex-1 flex-col">
        <header className="flex min-h-[76px] flex-wrap items-center justify-between gap-4 border-b border-outline-variant bg-surface-high px-5 py-3">
          <div>
            <div className="label-caps">Operator Console</div>
            <h1 className="text-[24px] font-bold uppercase leading-tight text-on-surface">
              {selectedProject?.name ?? 'No project registered'}
            </h1>
          </div>

          <div className="flex flex-wrap items-center gap-3">
            <div className="flex border border-outline-variant bg-surface-lowest p-1">
              <ModeButton
                active={mode === 'simulation'}
                disabled={runtimeActive}
                onClick={() => setMode('simulation')}
              >
                SIM
              </ModeButton>
              <ModeButton
                active={mode === 'real'}
                tone="real"
                disabled={runtimeActive}
                onClick={() => setMode('real')}
              >
                REAL
              </ModeButton>
            </div>
            {runtimeActive && (
              <div className="flex items-center gap-1.5 rounded border border-outline-variant bg-surface px-3 py-1.5 text-[12px] font-bold uppercase text-on-surface-variant">
                <Lock size={12} />
                {runtime.mode === 'real' ? (
                  <span className="text-tertiary">Real Mode Active</span>
                ) : (
                  <span className="text-primary">Sim Mode Active</span>
                )}
              </div>
            )}
            <button
              disabled={!canStart || busy !== null}
              onClick={() => startProject(false)}
              className="flex h-12 items-center gap-2 bg-primary px-5 font-bold uppercase text-on-primary disabled:cursor-not-allowed disabled:opacity-40 hover:brightness-110"
            >
              {busy === 'start' ? <Loader2 className="animate-spin" size={18} /> : <PlayCircle size={18} />}
              Start Project
            </button>
            <button
              disabled={!canStop || busy !== null}
              onClick={emergencyHalt}
              className="flex h-12 items-center gap-2 border-2 border-error bg-error px-5 font-bold uppercase text-on-error disabled:cursor-not-allowed disabled:opacity-40 hover:bg-error-container hover:text-on-error-container"
            >
              <ShieldAlert size={18} />
              E-Halt
            </button>
          </div>
        </header>

        {error && (
          <div className="flex items-center justify-between gap-3 border-b border-error bg-error-container px-5 py-3 text-on-error-container">
            <div className="flex items-center gap-3">
              <AlertTriangle size={18} />
              <span className="font-semibold">{error}</span>
            </div>
            <button onClick={() => setError(null)} aria-label="Dismiss error">
              <X size={18} />
            </button>
          </div>
        )}

        <section className="grid min-h-0 flex-1 grid-cols-1 overflow-y-auto lg:grid-cols-[minmax(0,1fr)_420px]">
          <div className="space-y-5 p-5">
            <RuntimeOverview
              runtime={runtime}
              project={selectedProject}
              manifest={manifest}
              onOpenFoxglove={openFoxglove}
              busy={busy}
            />

            <WorkflowPanel
              workflows={workflows}
              runtime={runtime}
              busy={busy}
              onExecute={executeWorkflow}
            />

            <ProcessPanel processes={runtime.processes ?? []} />
          </div>

          <aside className="min-h-[520px] border-l border-outline-variant bg-surface-low">
            <LogsPanel logs={logs} runtime={runtime} />
          </aside>
        </section>

        <footer className="flex min-h-12 items-center justify-between gap-4 border-t border-outline-variant bg-surface-high px-5 py-2">
          <div className="flex items-center gap-3 text-[14px]">
            <BrainCircuit size={18} className="text-primary" />
            <span>
              Supervisor: {runtime.error_message || supervisorMessage(runtime)}
            </span>
          </div>
          <div className="flex gap-2">
            {deferredPrompt && (
              <button
                onClick={installPWA}
                className="flex h-9 items-center gap-2 border border-primary px-3 text-[13px] font-bold uppercase text-primary hover:bg-primary/10"
              >
                <Download size={15} />
                Install App
              </button>
            )}
            <IconCommand
              label="Restart runtime"
              disabled={!canStop || busy !== null}
              onClick={restartRuntime}
              icon={<RotateCcw size={17} />}
            />
            <IconCommand
              label="Kill simulation"
              disabled={!canStop || runtime.mode !== 'simulation' || busy !== null}
              onClick={() => stopRuntime('kill_simulation')}
              icon={<Zap size={17} />}
            />
          </div>
        </footer>
      </main>

      {runtime.safety_state === 'emergency_halted' && (
        <div className="absolute inset-0 z-50 flex items-center justify-center bg-black/80 p-6 backdrop-blur-sm">
          <div className="max-w-2xl border border-error bg-surface-low p-8 text-center shadow-2xl">
            <AlertTriangle size={88} className="mx-auto mb-5 text-error" />
            <h2 className="text-[36px] font-bold uppercase leading-tight text-error">
              Emergency Halt Active
            </h2>
            <p className="mt-3 text-on-surface-variant">
              Robot motion has been halted. Runtime infrastructure remains available for diagnostics and controlled recovery.
            </p>
            <div className="mt-7 flex flex-wrap justify-center gap-3">
              <button
                onClick={restartRuntime}
                disabled={busy !== null}
                className="h-12 border border-outline px-6 font-bold uppercase hover:bg-surface-variant disabled:opacity-40"
              >
                Restart Runtime
              </button>
              <button
                onClick={() => stopRuntime('shutdown_runtime')}
                disabled={busy !== null}
                className="h-12 bg-error px-6 font-bold uppercase text-on-error hover:brightness-110 disabled:opacity-40"
              >
                Shutdown Runtime
              </button>
            </div>
          </div>
        </div>
      )}

      {realConfirmOpen && (
        <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/80 p-6 backdrop-blur-sm">
          <div className="w-full max-w-xl border border-tertiary bg-surface-low shadow-2xl">
            <div className="h-2 bg-tertiary" />
            <div className="p-7">
              <div className="flex gap-4">
                <AlertTriangle size={44} className="shrink-0 text-tertiary" />
                <div>
                  <h2 className="text-[28px] font-bold uppercase leading-none text-tertiary">
                    Physical Hardware Confirmation
                  </h2>
                  <p className="mt-3 text-on-surface-variant">
                    You are about to start {selectedProject?.name} in REAL mode. Confirm the robot cell is clear and hardware is ready.
                  </p>
                </div>
              </div>
              <div className="mt-6 border border-outline-variant bg-surface p-4">
                <div className="label-caps mb-2">Hardware Targets</div>
                {(manifest?.hardware ?? []).length > 0 ? (
                  <div className="space-y-2">
                    {manifest?.hardware.map((device) => (
                      <div key={device.id} className="flex justify-between gap-3 font-mono text-[13px]">
                        <span>{device.label}</span>
                        <span className="text-tertiary">{device.ip}</span>
                      </div>
                    ))}
                  </div>
                ) : (
                  <div className="text-on-surface-variant">No hardware entries are declared.</div>
                )}
              </div>
              <div className="mt-7 flex justify-end gap-3">
                <button
                  onClick={() => setRealConfirmOpen(false)}
                  className="h-12 border border-outline px-6 font-bold uppercase hover:bg-surface-variant"
                >
                  Cancel
                </button>
                <button
                  onClick={() => {
                    setRealConfirmOpen(false);
                    startProject(true);
                  }}
                  className="h-12 bg-tertiary px-6 font-bold uppercase text-black hover:brightness-110"
                >
                  Confirm REAL Start
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function RuntimeOverview({
  runtime,
  project,
  manifest,
  onOpenFoxglove,
  busy,
}: {
  runtime: RuntimeStatus;
  project: ProjectSummary | null;
  manifest: Manifest | null;
  onOpenFoxglove: () => void;
  busy: string | null;
}) {
  return (
    <div className="grid grid-cols-1 gap-4 xl:grid-cols-4">
      <MetricCard icon={<LayoutDashboard size={18} />} label="Runtime" value={runtime.state} tone={runtime.state} />
      <MetricCard icon={<Bot size={18} />} label="Robot" value={project?.robot_model || 'Unspecified'} />
      <MetricCard icon={<Hand size={18} />} label="End Effector" value={project?.end_effector || 'Unspecified'} />
      <MetricCard icon={<Radio size={18} />} label="Bridge" value={runtime.bridge_status || 'unknown'} />

      <div className="border border-outline-variant bg-surface-low p-5 xl:col-span-4">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <div className="label-caps">Project Description</div>
            <p className="mt-2 max-w-4xl text-on-surface-variant">
              {manifest?.project.description || 'Select a registered manifest-backed project to begin.'}
            </p>
          </div>
          <div className="flex flex-col items-end gap-2">
            <button
              onClick={onOpenFoxglove}
              disabled={busy !== null}
              className="flex h-11 items-center gap-2 border border-primary px-4 font-bold uppercase text-primary disabled:opacity-40 hover:bg-primary/10"
            >
              <ExternalLink size={17} />
              Open Foxglove
            </button>
            {manifest?.runtime?.foxglove?.enabled !== false && (() => {
              const port = manifest?.runtime?.foxglove?.port ?? 8765;
              const wsUrl = `ws://localhost:${port}`;
              return (
                <div className="flex items-center gap-2 font-mono text-[12px] text-on-surface-variant">
                  <span className="select-all">{wsUrl}</span>
                  <button
                    title="Copy WebSocket address"
                    onClick={() => navigator.clipboard.writeText(wsUrl)}
                    className="rounded p-1 hover:bg-surface-variant"
                  >
                    <Copy size={13} />
                  </button>
                </div>
              );
            })()}
          </div>
        </div>
        <div className="mt-5 grid grid-cols-1 gap-3 md:grid-cols-3">
          {(manifest?.topics ?? []).map((topic) => (
            <div key={topic.topic} className="border border-outline-variant bg-surface p-3">
              <div className="font-mono text-[13px] text-primary">{topic.topic}</div>
              <div className="label-caps mt-1">{topic.display_type} / {topic.timeout_sec}s</div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

function WorkflowPanel({
  workflows,
  runtime,
  busy,
  onExecute,
}: {
  workflows: WorkflowButton[];
  runtime: RuntimeStatus;
  busy: string | null;
  onExecute: (label: string) => void;
}) {
  return (
    <div className="border border-outline-variant bg-surface-low p-5">
      <div className="mb-4 flex items-center justify-between gap-3">
        <div>
          <h2 className="text-[20px] font-bold uppercase">Workflow Commands</h2>
          <div className="label-caps mt-1">Manifest-defined operator actions</div>
        </div>
        <Circle size={16} className={runtime.state === 'running' ? 'fill-primary text-primary' : 'text-outline'} />
      </div>
      <div className="grid grid-cols-1 gap-3 md:grid-cols-2 xl:grid-cols-4">
        {workflows.length === 0 && (
          <div className="border border-outline-variant bg-surface p-4 text-on-surface-variant">
            No workflow buttons declared in this manifest.
          </div>
        )}
        {workflows.map((workflow) => {
          const disabled =
            busy !== null ||
            (workflow.requires_running && runtime.state !== 'running') ||
            (runtime.mode && !workflow.allowed_modes.includes(runtime.mode));
          return (
            <button
              key={workflow.label}
              disabled={disabled}
              onClick={() => onExecute(workflow.label)}
              className="min-h-28 border border-outline-variant bg-surface p-4 text-left transition-colors disabled:cursor-not-allowed disabled:opacity-40 hover:border-primary hover:bg-surface-high"
            >
              <div className="flex items-center gap-2 font-bold uppercase">
                {busy === `workflow:${workflow.label}` ? <Loader2 className="animate-spin" size={17} /> : <PlayCircle size={17} />}
                {workflow.label}
              </div>
              <div className="mt-3 line-clamp-2 font-mono text-[12px] text-on-surface-variant">
                {workflow.action}
              </div>
            </button>
          );
        })}
      </div>
    </div>
  );
}

function ProcessPanel({ processes }: { processes: ProcessInfo[] }) {
  return (
    <div className="border border-outline-variant bg-surface-low p-5">
      <h2 className="text-[20px] font-bold uppercase">Managed Processes</h2>
      <div className="mt-4 overflow-hidden border border-outline-variant">
        <div className="grid grid-cols-[1fr_100px_100px_80px] bg-surface-high px-3 py-2 label-caps">
          <span>Role</span>
          <span>PID</span>
          <span>State</span>
          <span>Restarts</span>
        </div>
        {processes.length === 0 ? (
          <div className="bg-surface p-4 text-on-surface-variant">No managed processes are active.</div>
        ) : (
          processes.map((process) => (
            <div key={process.role} className="grid grid-cols-[1fr_100px_100px_80px] border-t border-outline-variant bg-surface px-3 py-3 font-mono text-[13px]">
              <span>{process.role}</span>
              <span>{process.pid ?? '-'}</span>
              <span className="text-primary">{process.state}</span>
              <span>{process.restart_count}</span>
            </div>
          ))
        )}
      </div>
    </div>
  );
}

function LogsPanel({ logs, runtime }: { logs: LogEntry[]; runtime: RuntimeStatus }) {
  const [activeTab, setActiveTab] = useState<string>('ALL');
  const logEndRef = React.useRef<HTMLDivElement>(null);

  // Collect all unique roles in order of first appearance
  const roles = useMemo(() => {
    const seen = new Set<string>();
    const order: string[] = [];
    for (const e of logs) {
      const r = e.role ?? e.process ?? 'runtime';
      if (!seen.has(r)) { seen.add(r); order.push(r); }
    }
    return order;
  }, [logs]);

  // If the active tab no longer exists (e.g. runtime stopped), fall back to ALL
  const effectiveTab = activeTab === 'ALL' || roles.includes(activeTab) ? activeTab : 'ALL';

  const visibleLogs = useMemo(() => {
    const all = logs.slice(-500);
    if (effectiveTab === 'ALL') return all;
    return all.filter((e) => (e.role ?? e.process ?? 'runtime') === effectiveTab);
  }, [logs, effectiveTab]);

  // Count errors per role for the indicator dot
  const errorRoles = useMemo(() => {
    const counts: Record<string, number> = {};
    for (const e of logs) {
      if (isErrorLog(e)) {
        const r = e.role ?? e.process ?? 'runtime';
        counts[r] = (counts[r] ?? 0) + 1;
      }
    }
    return counts;
  }, [logs]);

  // Auto-scroll to bottom when new logs arrive for the active tab
  useEffect(() => {
    logEndRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [visibleLogs]);

  const tabs = ['ALL', ...roles];

  return (
    <div className="flex h-full min-h-0 flex-col">
      {/* Header */}
      <div className="flex min-h-12 items-center justify-between border-b border-outline-variant bg-surface-high px-4">
        <div className="flex items-center gap-2">
          <Terminal size={16} className="text-primary" />
          <h2 className="text-[13px] font-bold uppercase tracking-widest">Runtime Logs</h2>
        </div>
        <div className="label-caps flex items-center gap-2 text-on-surface-variant">
          <Wifi size={13} />
          {runtime.project_id ?? 'idle'}
        </div>
      </div>

      {/* Tab bar */}
      <div className="flex min-h-9 items-end overflow-x-auto border-b border-outline-variant bg-surface scrollbar-none">
        {tabs.map((tab) => {
          const isActive = effectiveTab === tab;
          const hasError = tab !== 'ALL' && (errorRoles[tab] ?? 0) > 0;
          return (
            <button
              key={tab}
              onClick={() => setActiveTab(tab)}
              className={`relative flex shrink-0 items-center gap-1.5 border-b-2 px-3 py-2 text-[11px] font-bold uppercase tracking-wider transition-colors ${
                isActive
                  ? 'border-primary bg-surface-low text-primary'
                  : 'border-transparent text-on-surface-variant hover:border-outline hover:bg-surface-low hover:text-on-surface'
              }`}
            >
              {tab === 'ALL' ? (
                <span className="opacity-70">≡</span>
              ) : (
                <span className={`h-1.5 w-1.5 rounded-full ${hasError ? 'bg-error' : isActive ? 'bg-primary' : 'bg-outline'}`} />
              )}
              {tab}
              {tab !== 'ALL' && logs.filter((e) => (e.role ?? e.process ?? 'runtime') === tab).length > 0 && (
                <span className={`ml-0.5 rounded px-1 text-[9px] ${isActive ? 'bg-primary/20 text-primary' : 'bg-surface-variant text-on-surface-variant'}`}>
                  {logs.filter((e) => (e.role ?? e.process ?? 'runtime') === tab).length}
                </span>
              )}
            </button>
          );
        })}
      </div>

      {/* Log output */}
      <div className="min-h-0 flex-1 overflow-y-auto bg-surface-lowest p-3 font-mono text-[11.5px] leading-relaxed">
        {visibleLogs.length === 0 ? (
          <div className="flex h-full items-center justify-center text-on-surface-variant opacity-50">
            {logs.length === 0 ? 'Waiting for runtime output...' : `No output from ${effectiveTab}`}
          </div>
        ) : (
          <div className="space-y-0.5">
            {visibleLogs.map((entry, index) => {
              const role = entry.role ?? entry.process ?? 'runtime';
              const isErr = isErrorLog(entry);
              return (
                <div
                  key={`${entry.timestamp ?? index}-${index}`}
                  className={`flex gap-2 border-l-2 px-2 py-0.5 ${
                    isErr
                      ? 'border-error bg-error/10 text-error'
                      : entry.stream === 'stdout'
                      ? 'border-primary/30 text-on-surface'
                      : 'border-outline-variant text-on-surface-variant'
                  }`}
                >
                  <span className="w-[68px] shrink-0 text-secondary opacity-60">{formatLogTime(entry.timestamp)}</span>
                  {effectiveTab === 'ALL' && (
                    <span className="w-[96px] shrink-0 truncate text-tertiary">{role}</span>
                  )}
                  <span className="min-w-0 break-all">{entry.line ?? entry.message ?? JSON.stringify(entry)}</span>
                </div>
              );
            })}
            <div ref={logEndRef} />
          </div>
        )}
      </div>
    </div>
  );
}


function MetricCard({
  icon,
  label,
  value,
  tone,
}: {
  icon: React.ReactNode;
  label: string;
  value: string;
  tone?: string;
}) {
  return (
    <div className="border border-outline-variant bg-surface-low p-4">
      <div className="flex items-center gap-2 label-caps">
        {icon}
        {label}
      </div>
      <div className={`mt-3 min-h-8 truncate font-mono text-[20px] font-bold uppercase ${toneClass(tone)}`}>
        {value}
      </div>
    </div>
  );
}

function ModeButton({
  active,
  tone,
  disabled,
  onClick,
  children,
}: {
  active: boolean;
  tone?: 'real';
  disabled?: boolean;
  onClick: () => void;
  children: React.ReactNode;
}) {
  return (
    <button
      onClick={onClick}
      disabled={disabled}
      title={disabled ? 'Stop the runtime before switching mode' : undefined}
      className={`h-10 px-4 font-bold uppercase transition-colors disabled:cursor-not-allowed disabled:opacity-40 ${
        active
          ? tone === 'real'
            ? 'bg-tertiary text-black'
            : 'bg-primary text-on-primary'
          : 'text-on-surface-variant hover:bg-surface-high'
      }`}
    >
      {children}
    </button>
  );
}

function IconCommand({
  label,
  disabled,
  onClick,
  icon,
}: {
  label: string;
  disabled: boolean;
  onClick: () => void;
  icon: React.ReactNode;
}) {
  return (
    <button
      title={label}
      aria-label={label}
      disabled={disabled}
      onClick={onClick}
      className="flex h-9 w-9 items-center justify-center border border-outline-variant text-on-surface-variant disabled:opacity-40 hover:border-primary hover:text-primary"
    >
      {icon}
    </button>
  );
}

function StatusDot({ state }: { state?: RuntimeState }) {
  const color =
    state === 'running' ? 'bg-primary' :
    state === 'starting' || state === 'stopping' ? 'bg-tertiary' :
    state === 'error' ? 'bg-error' :
    'bg-outline';
  return <span className={`inline-block h-2.5 w-2.5 rounded-full ${color}`} />;
}

function toneClass(tone?: string) {
  if (tone === 'running') return 'text-primary';
  if (tone === 'starting' || tone === 'stopping') return 'text-tertiary';
  if (tone === 'error') return 'text-error';
  return 'text-on-surface';
}

function supervisorMessage(runtime: RuntimeStatus) {
  if (runtime.safety_state === 'emergency_halted') return 'Emergency halt is active. Recovery requires operator action.';
  if (runtime.state === 'running') return 'Runtime is active. Monitoring process health and workflow commands.';
  if (runtime.state === 'starting') return 'Launch sequence is starting. Waiting for readiness signals.';
  if (runtime.state === 'error') return 'Runtime entered error state. Inspect logs and restart after correction.';
  return 'No active runtime session.';
}

function isErrorLog(entry: LogEntry) {
  return entry.stream === 'stderr' || entry.level === 'error' || /error|failed|fatal/i.test(entry.line ?? entry.message ?? '');
}

function formatLogTime(timestamp?: string) {
  if (!timestamp) return '--:--:--';
  const date = new Date(timestamp);
  if (Number.isNaN(date.getTime())) return '--:--:--';
  return date.toLocaleTimeString([], { hour12: false });
}
