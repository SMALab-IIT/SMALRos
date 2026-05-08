export type ViewMode = 'dashboard' | 'manual' | 'config' | 'logs' | 'supervisor';

export type SystemState = 'IDLE' | 'ARMING' | 'RUNNING' | 'FAULT';

export interface TelemetryData {
  kinematics: {
    j1: string;
    j2: string;
    j3: string;
  };
  gripper: {
    state: 'OPEN' | 'CLOSED';
    force: string;
  };
  vision: {
    fps: number;
    latency: string;
  };
  compute: {
    cpu: string;
    gpu: string;
  };
}

export interface LogEntry {
  id: string;
  timestamp: string;
  node: string;
  level: 'INFO' | 'WARN' | 'ERROR' | 'FATAL';
  message: string;
}
