RoboPlatform SRS v2.0    |    Foxglove Integration · Command Extension · Revised Architecture



|<p>**ROBOPLATFORM**</p><p>Universal Robotics Operations Platform</p><p>*Software Requirements Specification - v2.0*</p><p></p><p>-- Foxglove Integration  Command Extension  Revised Architecture --</p>|
| :-: |

|**Field**|**Value**|
| :- | :- |
|Document Version|v2.0 - Revised Draft|
|Supersedes|v1.0 SRS (May 2026)|
|Date|May 2026|
|Status|Internal - For Team Review|
|Key Changes|Foxglove replaces embedded 3D viewport · foxglove\_layout.json per project · Command Extension + Web Portal|

|<p>**ARCHITECTURE DECISION RECORD - v1.0 to v2.0**</p><p>v1.0 proposed building a custom embedded 3D viewport, joint telemetry panels, and node graph renderer inside the platform UI. This is revised in v2.0. The platform now delegates all visualization to Foxglove Studio - open-source, industry-standard, $40M funded, used by NVIDIA and Amazon. The platform retains: process lifecycle management, project registration, sim/real toggling, AI Supervisor, and the new Command Extension + Web Portal. This eliminates months of custom frontend scope and delivers a better operator experience from day one.</p>|
| :- |



|<p>**01  Introduction**</p><p>What changed, what stayed the same, and why</p>|
| :- |

## **1.1  Document Purpose**
This is version 2.0 of the RoboPlatform SRS. It supersedes v1.0 and reflects a refined architecture based on the decision to integrate Foxglove Studio as the visualization layer, replacing the previously planned custom 3D viewport and telemetry panels. All process orchestration capabilities from v1.0 remain unchanged.

## **1.2  What Changed from v1.0**

|**Area**|**v1.0 Approach**|**v2.0 Approach**|
| :- | :- | :- |
|3D Viewport|Custom WebGL / URDF renderer inside platform UI|Foxglove Studio - auto-launched in browser tab on project start|
|Joint Telemetry|Custom bar-graph panels in platform UI|Foxglove panels - pre-configured via foxglove\_layout.json|
|Camera / Point Cloud|Custom camera feed panel in platform UI|Foxglove panels - pre-configured via foxglove\_layout.json|
|Node Graph|Custom ROS node graph renderer|Foxglove Topic Graph panel|
|Workflow Controls|workflow\_buttons in roboplatform.yaml|commands in manifest + Command Extension (browser) + Command Web Portal|
|WebSocket Bridge|Custom rclpy topic → WebSocket bridge|foxglove\_bridge - C++, installed via apt, launched by engine|

## **1.3  What Did Not Change**
- Project registration via GitHub repo + roboplatform.yaml manifest
- Project-agnostic backend engine - reads manifest, runs correct launch files in order
- Ordered launch sequence with readiness signals per launch file
- Hardware pre-check (ping tests before real-mode launch)
- Sim / Real toggle - full process stack restart in correct mode
- Clean shutdown - SIGINT all managed processes, SIGKILL after timeout
- AI Supervisor - log monitoring, topic health, plain-language error messages
- Multi-project dashboard - operator selects project, engine orchestrates everything
- In-memory project registry with state tracking (Idle / Running / Error)
- Existing backend implementation: FastAPI + manifest\_parser.py + ProjectRegistry singleton



|<p>**02  Revised System Architecture**</p><p>Four components, clear ownership boundaries</p>|
| :- |

## **2.1  Component Overview**

|**Component**|**Owner**|**Responsibility**|
| :- | :- | :- |
|RoboPlatform UI + Engine|Us - build it|Project dashboard, sim/real toggle, start/stop controls, AI Supervisor status, process lifecycle management|
|Foxglove Studio|Open source - we configure it|3D robot model, joint telemetry, camera feed, point cloud, topic graph - all via pre-loaded project layout file|
|foxglove\_bridge|Open source - we launch it|C++ WebSocket server, auto-subscribes to all ROS topics, streams to Foxglove on port 8765|
|Command Extension + Portal|Us - build it|Browser extension + standalone web page for triggering workflow commands (bringup, color sort, etc.) without a terminal|

## **2.2  Runtime Sequence - Operator Presses Run**

|**Step**|**Actor**|**Action**|
| :- | :- | :- |
|1|Platform Engine|Validates manifest, pings all declared hardware IPs, sources ROS 2 workspace|
|2|Platform Engine|Spawns launch files in manifest order, waits for each readiness signal before next|
|3|Platform Engine|Launches foxglove\_bridge as managed subprocess (port 8765)|
|4|Platform Engine|Opens Foxglove Studio in a new browser tab with foxglove\_layout.json pre-loaded|
|5|Foxglove Studio|Connects to bridge, loads layout - 3D view, joints, camera, topic graph all appear|
|6|Platform UI|Shows process health panel, AI Supervisor status bar, command bar|
|7|Operator|Uses Platform UI for project control, Foxglove for monitoring, Command Extension/Portal for workflow commands|

## **2.3  What the Platform UI Owns in v2.0**
*The platform UI is NOT a visualization tool. Foxglove does visualization. The platform UI is a control panel and health monitor.*

- **Project header bar:** Project name, robot model, mode badge (SIM / REAL), current state (Idle / Running / Error)
- **Control row:** Run, Stop, Sim/Real toggle, Open Foxglove button (also auto-opens on Run)
- **AI Supervisor status bar:** Always visible. Severity color-coded. Click to expand full diagnosis and recovery steps.
- **Process health panel:** All managed subprocesses with state (Running / Crashed / Starting). Click to view stdout/stderr tail.
- **Command bar:** Workflow command buttons from manifest - same commands also accessible in Extension and Portal.



|<p>**03  Foxglove Studio Integration**</p><p>Auto-launch, per-project layouts, and foxglove\_bridge</p>|
| :- |

## **3.1  Why Foxglove**
Foxglove Studio is the industry standard for ROS 2 visualization. It raised $40M Series B in November 2025 and is used by NVIDIA, Amazon, Anduril, and hundreds of robotics teams. It is browser-based (no ROS install needed on the viewing machine), supports URDF 3D rendering, joint states, camera feeds, point clouds, and topic graphs out of the box, and layouts are portable JSON files that can be committed to a project repo.

By integrating Foxglove instead of building custom visualization panels, the platform eliminates significant frontend scope and delivers a better operator experience from day one. Foxglove is a dependency, not a competitor.

## **3.2  foxglove\_bridge - The WebSocket Layer**
### **3.2.1  Installation (one-time on platform host)**
sudo apt install ros-humble-foxglove-bridge

### **3.2.2  How the engine launches it**
\# Platform engine launches this as a managed subprocess after project launch files:

ros2 launch foxglove\_bridge foxglove\_bridge\_launch.xml

\# Default port: 8765

\# Auto-subscribes to ALL topics - no configuration needed

\# Foxglove layout controls what is displayed, not the bridge

*foxglove\_bridge is C++ and significantly more stable and performant than rosbridge\_suite for ROS 2. It is the ROS 2 recommended WebSocket bridge as of 2024.*

### **3.2.3  Engine injects bridge automatically**
The developer does NOT declare foxglove\_bridge in the manifest. The engine appends it after all project launch files, every time.

\# Injected by engine internally (not written by developer):

\- role: foxglove\_bridge

`  `command: ros2 launch foxglove\_bridge foxglove\_bridge\_launch.xml

`  `readiness\_signal: "Foxglove WebSocket server started"

`  `port: 8765   # from foxglove.bridge\_port in manifest (default 8765)

## **3.3  Foxglove Auto-Launch**
When all readiness signals are confirmed, the engine opens Foxglove in a new browser tab with the project layout pre-loaded.

### **3.3.1  Deep-link URL format**
\# Foxglove desktop app:

foxglove://open?ds=foxglove-websocket&ds.url=ws://localhost:8765&layoutUrl=file:///abs/path/foxglove\_layout.json

\# Foxglove web app (fallback):

https://app.foxglove.dev/?ds=foxglove-websocket&ds.url=ws://ROBOT\_IP:8765

\# Note: web app cannot load file:// layouts - engine must serve layout via HTTP

### **3.3.2  Engine serves layout over HTTP (supports both desktop + web)**
\# Engine exposes:  GET /foxglove/layout/{project\_id}

\# Returns the foxglove\_layout.json content with correct CORS headers

\# Desktop URL: foxglove://open?ds=foxglove-websocket&ds.url=ws://localhost:8765&layoutUrl=http://localhost:8000/foxglove/layout/{id}

\# Web URL:     https://app.foxglove.dev/?ds=foxglove-websocket&ds.url=ws://localhost:8765&layoutUrl=http://localhost:8000/foxglove/layout/{id}

## **3.4  foxglove\_layout.json - Per-Project Panel Configuration**
Every project repository must include a foxglove\_layout.json file alongside roboplatform.yaml. This file defines exactly which panels appear, which topics they subscribe to, and how they are arranged for that specific project.

### **3.4.1  File location convention**
my\_robot\_project/

`  `roboplatform.yaml          <- platform manifest

`  `foxglove\_layout.json       <- Foxglove panel layout for this project

`  `src/                       <- ROS 2 packages

### **3.4.2  Panels typically configured per project**

|**Panel type**|**Configured by**|**JAKA Visual Inspection example**|
| :- | :- | :- |
|3D Panel|URDF URL, TF topic, point cloud topic|Arm URDF, /tf\_static camera targets, /camera/depth/color/points overlay|
|Image Panel|Topic subscription|/camera/color/image\_raw|
|Plot Panel|Topic path, field, time window|Joint velocities, TCP position over time|
|Raw Messages Panel|Topic subscription|/robot\_states - collision, E-Stop, in-position flags|
|Topic Graph Panel|No config needed|Live node/topic connection graph|

### **3.4.3  How to create a layout file (developer task, one-time per project)**
- Launch the project manually (or use platform Run)
- Open Foxglove Studio and connect to ws://localhost:8765
- Add and configure panels for the project
- File -> Export Layout -> Save as foxglove\_layout.json in the project root
- Commit the file to the project repo

*This is a one-time developer task per project. Operators never touch it. The platform loads and presents the pre-built layout automatically on every Run.*

## **3.5  Foxglove Cleanup on Stop**
When the operator stops a project, the platform sends SIGINT to foxglove\_bridge. The Foxglove browser tab remains open and shows "Connection lost" - this is expected behaviour. On next project Run the tab can be reused by pressing the "Open Foxglove" button, or a new tab will be opened automatically.



|<p>**04  Command Extension + Web Portal**</p><p>The operator workflow control surface</p>|
| :- |

## **4.1  The Problem**
The platform UI handles project lifecycle (start, stop, mode switch). Foxglove handles visualization. The third category is workflow commands - project-specific actions like Bringup, Color Sorting, Pick and Place, Manual Control. These are defined per project in the manifest and must be triggerable by an operator without a terminal.

Rather than only rendering these as static buttons in the platform UI, the architecture provides two additional surfaces: a browser extension and a standalone web portal. All three surfaces (platform UI buttons, extension, portal) call the same backend Command API - they are just different ways to reach the same commands.

## **4.2  Three Surfaces, One API**

|**Surface**|**What it is**|**Best for**|
| :- | :- | :- |
|Platform UI Command Bar|Command buttons rendered in the platform workspace screen|Quick access when the operator has the platform UI open|
|Command Extension|Browser extension that injects a sidebar panel into any tab - including Foxglove|Operators who want commands accessible inside Foxglove without switching tabs|
|Command Web Portal|Standalone web page served by the engine at /portal, accessible from any device|Tablet mounted near the robot cell, or second screen dedicated to commands|

## **4.3  Command Extension Design**
### **4.3.1  Architecture**
Browser Extension (Chrome/Firefox)

`  `└─ Sidebar panel (React)

`       `├─ GET http://localhost:8000/commands/active

`       `│    → returns project name, mode, status, command list

`       `├─ Renders command buttons - disabled if system not Running

`       `├─ POST http://localhost:8000/commands/execute

`       `│    body: { command\_id: "color\_sort" }

`       `└─ GET http://localhost:8000/commands/output/{execution\_id}  [SSE stream]

### **4.3.2  Sidebar panel contents**
- Project name badge and mode indicator (SIM / REAL)
- AI Supervisor status (last message, severity color)
- Command buttons - one per command in manifest, mode-filtered
- Each button: label, description tooltip, confirm dialog if confirm: true
- Execution output: last 20 lines of stdout for most recent command
- Buttons disabled when project is not in Running state

### **4.3.3  Foxglove tab injection**
The extension detects when the active tab is Foxglove (by matching the URL pattern app.foxglove.dev/\* or foxglove://). It adjusts the sidebar position to avoid overlapping Foxglove panels. This means the operator can monitor the robot in Foxglove and trigger commands without ever leaving the tab.

## **4.4  Command Web Portal Design**
### **4.4.1  Served by the platform engine**
\# FastAPI serves portal at:

GET http://localhost:8000/portal

\# Accessible from any device on the local network - no install, no login (v1)

### **4.4.2  Portal layout**
- Header: Project name, mode badge, system status, hardware ping indicators
- Command grid: One card per command. Each card has label, description, Run button, and output log (last 20 lines)
- System log panel: Rolling tail of AI Supervisor messages
- Designed for tablet: minimum 48px tap targets, large text, no hover-only interactions

## **4.5  Command API Endpoints**

|**Method**|**Endpoint**|**Description**|
| :- | :- | :- |
|GET|/commands/active|Running project name, mode, status, full command list from manifest|
|POST|/commands/execute|Execute a command by ID. Returns execution\_id. Runs action string as subprocess.|
|GET|/commands/output/{execution\_id}|Server-Sent Events stream of stdout/stderr for a command execution|
|GET|/foxglove/layout/{project\_id}|Serves foxglove\_layout.json over HTTP so Foxglove web app can load it|
|GET|/portal|Serves the Command Web Portal HTML page|
|GET|/health|Platform health, AI Supervisor status, hardware ping results|

## **4.6  Command Definition in roboplatform.yaml**
commands:

`  `- id: bringup

`    `label: "Bringup"

`    `description: "Initialize robot arm, gripper, and camera drivers"

`    `action: "ros2 launch jaka\_planner moveit\_server.launch.py ip:=192.168.0.50"

`    `mode: [real]          # only available in real mode

`    `confirm: false        # no confirmation dialog

`  `- id: color\_sort

`    `label: "Color Sorting"

`    `description: "Start the color-based object sorting pipeline"

`    `action: "ros2 run color\_sort color\_sort\_node"

`    `mode: [real, sim]     # available in both modes

`    `confirm: true         # shows confirmation dialog before executing

`  `- id: manual\_control

`    `label: "Manual Arm Control"

`    `description: "Open manual joint control panel"

`    `action: "ros2 run jaka\_visual\_inspection manual\_gui\_node"

`    `mode: [real]

`    `confirm: false

*Commands marked mode: [real] are hidden/disabled in sim mode. Commands marked mode: [sim] are hidden in real mode. This prevents accidental hardware commands during simulation.*



|<p>**05  Updated roboplatform.yaml Schema - v2.0**</p><p>All changes from v1.0 marked</p>|
| :- |

## **5.1  Full Schema (v2.0)**
\# roboplatform.yaml - v2.0

project:

`  `name: "Visual Inspection System"

`  `description: "JAKA Zu5 with RealSense and 2FG7 gripper"

`  `robot\_model: "JAKA Zu5"

`  `end\_effector: "OnRobot 2FG7"

`  `icon: "assets/project\_icon.png"

workspace:

`  `ros2\_path: "~/Pictures/jaka\_ws"

`  `ros2\_distro: "humble"

hardware:

`  `- id: robot\_controller

`    `ip: "192.168.0.50"

`    `label: "JAKA Zu5 controller"

`  `- id: gripper\_compute\_box

`    `ip: "192.168.0.75"

`    `label: "OnRobot Compute Box"

foxglove:                              # NEW in v2.0

`  `layout\_file: "foxglove\_layout.json" # path relative to manifest directory

`  `bridge\_port: 8765                   # default, override per project if needed

`  `auto\_open: true                     # open browser tab automatically on Run

launch\_sequence:                       # unchanged from v1.0

`  `simulation:

`    `- role: sim\_stack

`      `file: "jaka\_visual\_inspection/simulation.launch.py"

`      `readiness\_signal: "RViz initialized"

`    `- role: app

`      `file: "jaka\_visual\_inspection/auto\_planner\_node.py"

`      `readiness\_signal: "front menu ready"

`  `real:

`    `- role: robot\_driver

`      `file: "jaka\_planner/moveit\_server.launch.py"

`      `args: "ip:=192.168.0.50 model:=zu5 use\_gripper:=true gripper\_ip:=192.168.0.75 use\_camera:=true"

`      `readiness\_signal: "Login Success"

`    `- role: moveit\_config

`      `file: "jaka\_zu5\_moveit\_config/demo.launch.py"

`      `args: "use\_rviz\_sim:=false"

`      `readiness\_signal: "MoveIt pipeline active"

`    `- role: app

`      `file: "jaka\_visual\_inspection/auto\_planner\_node.py"

`      `readiness\_signal: "front menu ready"

`  `# foxglove\_bridge is auto-injected by the engine - do NOT declare it here

topics:                                # CHANGED in v2.0

`  `# Used for AI Supervisor health monitoring ONLY.

`  `# display\_type field removed - Foxglove layout controls display.

`  `- topic: "/joint\_states"

`    `timeout\_sec: 2

`  `- topic: "/robot\_states"

`    `timeout\_sec: 3

`  `- topic: "/camera/color/image\_raw"

`    `timeout\_sec: 5

commands:                              # CHANGED in v2.0 - replaces workflow\_buttons

`  `- id: bringup

`    `label: "Bringup"

`    `description: "Initialize robot arm, gripper, and camera"

`    `action: "ros2 launch jaka\_planner moveit\_server.launch.py ip:=192.168.0.50"

`    `mode: [real]

`    `confirm: false

`  `- id: color\_sort

`    `label: "Color Sorting"

`    `description: "Start the color-based sorting pipeline"

`    `action: "ros2 run color\_sort color\_sort\_node"

`    `mode: [real, sim]

`    `confirm: true

## **5.2  Schema Changes Summary**

|**Field**|**Status**|**Notes**|
| :- | :- | :- |
|project.\*|Unchanged|No changes from v1.0|
|workspace.\*|Unchanged|No changes from v1.0|
|hardware.\*|Unchanged|No changes from v1.0|
|foxglove.\*|NEW|layout\_file, bridge\_port, auto\_open - all new in v2.0|
|launch\_sequence.\*|Unchanged|foxglove\_bridge auto-injected by engine - not declared by developer|
|topics.\*.display\_type|REMOVED|No longer needed - Foxglove layout controls display|
|topics.\*.timeout\_sec|Unchanged|Still used by AI Supervisor for topic health monitoring|
|workflow\_buttons|REMOVED|Replaced by commands section|
|commands|NEW|Richer replacement: id, label, description, action, mode, confirm fields|



|<p>**06  Current Backend Implementation**</p><p>What is already built - the foundation for v2.0</p>|
| :- |

*This section documents the backend as it exists today. All v2.0 features build on top of this foundation.*

## **6.1  Technology Stack**

|**Layer**|**Technology**|**Status**|
| :- | :- | :- |
|API Framework|FastAPI (Python)|Built - serving POST /projects/register and GET /projects|
|Manifest Parsing|PyYAML + Pydantic|Built - load\_manifest() in manifest\_parser.py|
|Project Registry|In-memory singleton (Python dict)|Built - ProjectRegistry in project\_registry.py|
|Process Manager|Python subprocess|Not yet built - Phase 1 priority|
|AI Supervisor|Claude API (claude-sonnet-4-6)|Not yet built - Phase 2 priority|
|Frontend|To be decided|Not yet started - Phase 1|

## **6.2  File Structure (Current)**
app/

`  `main.py                    <- FastAPI entry point

`  `routers/

`    `projects.py              <- POST /projects/register, GET /projects

`  `engine/

`    `manifest\_parser.py       <- load\_manifest() - YAML to Pydantic model

`  `models/

`    `project.py               <- ProjectInfo, Manifest Pydantic models

`  `services/

`    `project\_registry.py      <- ProjectRegistry singleton (in-memory)

## **6.3  Project Registration Flow (Implemented)**

|**Step**|**Component**|**Action**|
| :- | :- | :- |
|1|Client|POST /projects/register  { manifest\_path: "~/my\_ws/roboplatform.yaml" }|
|2|projects.py|Receives request, calls load\_manifest(manifest\_path)|
|3|manifest\_parser.py|Opens YAML, validates against Manifest Pydantic model. Raises 422 if required fields missing.|
|4|project\_registry.py|Stores parsed manifest in ProjectRegistry singleton with state: Idle|
|5|projects.py|Returns 201 Created with ProjectSummary (id, name, robot\_model, state)|

## **6.4  Pydantic Models (Current - to be updated for v2.0)**
\# app/models/project.py  (current)

class ProjectInfo(BaseModel):

`    `name: str

`    `description: Optional[str]

`    `robot\_model: str

`    `end\_effector: Optional[str]

class Manifest(BaseModel):

`    `project: ProjectInfo

`    `workspace: WorkspaceConfig

`    `hardware: List[HardwareDevice]

`    `launch\_sequence: LaunchSequence

`    `topics: List[TopicConfig]

`    `# v2.0 additions needed:

`    `foxglove: Optional[FoxgloveConfig]    # NEW

`    `commands: List[CommandConfig]          # replaces workflow\_buttons

## **6.5  Build Priority - What Comes Next**

|**Feature**|**Priority**|**Depends on**|
| :- | :- | :- |
|Manifest v2.0 schema update (foxglove, commands)|Must Have - Phase 1|manifest\_parser.py + models update|
|Process manager (spawn/kill/monitor)|Must Have - Phase 1|Registry (done)|
|Hardware ping pre-check|Must Have - Phase 1|Process manager|
|foxglove\_bridge auto-launch|Must Have - Phase 1|Process manager|
|Foxglove browser tab auto-open + layout serving|Must Have - Phase 1|foxglove\_bridge running|
|Platform UI - dashboard + workspace|Must Have - Phase 1|GET /projects (done)|
|AI Supervisor log ingestion + LLM integration|Must Have - Phase 2|Process manager (stdout capture)|
|Command execute API + SSE output stream|Must Have - Phase 2|Process manager|
|Command Web Portal (/portal)|Must Have - Phase 2|Command execute API|
|Browser extension|Should Have - Phase 3|Command execute API|



|<p>**07  Functional Requirements v2.0**</p><p>New and updated requirements</p>|
| :- |

## **7.1  Foxglove Integration**

|**ID**|**Requirement**|**Priority**|
| :- | :- | :- |
|FG-01|Engine shall launch foxglove\_bridge as a managed subprocess for every project start, on port configured in manifest (default 8765).|Must Have|
|FG-02|Engine shall open Foxglove Studio in a new browser tab automatically when all project readiness signals are confirmed.|Must Have|
|FG-03|Engine shall serve GET /foxglove/layout/{project\_id} returning the project foxglove\_layout.json with CORS headers for web app compatibility.|Must Have|
|FG-04|Each project shall include foxglove\_layout.json at the path declared in manifest. Engine shall validate this file exists at registration time.|Must Have|
|FG-05|Engine shall terminate foxglove\_bridge (SIGINT then SIGKILL after 5s) when a project is stopped or mode-switched.|Must Have|
|FG-06|Platform UI shall provide an Open Foxglove button that re-opens the Foxglove tab at any time during a running project.|Must Have|

## **7.2  Command Extension + Portal**

|**ID**|**Requirement**|**Priority**|
| :- | :- | :- |
|CE-01|Engine shall expose GET /commands/active returning running project name, mode, status, and full command list.|Must Have|
|CE-02|Engine shall expose POST /commands/execute running the command action string as a managed subprocess, returning an execution\_id.|Must Have|
|CE-03|Engine shall expose GET /commands/output/{execution\_id} streaming stdout/stderr as Server-Sent Events.|Must Have|
|CE-04|Commands declared mode: [real] shall only be active (non-disabled) when project is in real mode. Mode: [sim] only active in sim mode.|Must Have|
|CE-05|Commands with confirm: true shall require explicit confirmation in extension and portal before execution.|Must Have|
|CE-06|Command Web Portal shall be served at /portal, accessible from any local network device without installation.|Must Have|
|CE-07|Portal shall be tablet-optimised: minimum 48px tap targets, no hover-only interactions.|Should Have|
|CE-08|Browser extension shall render command sidebar in any tab, adjusting position when active tab is Foxglove.|Should Have|

## **7.3  Retained from v1.0**
All requirements from v1.0 Sections 4.1 (Project Management) and 4.2 (Runtime Orchestration) remain in force. Section 4.3 (Workspace UI) requirements UI-01 through UI-04 (visualization panels) are superseded by FG-01 through FG-06. UI-05 (workflow controls) is superseded by CE-01 through CE-08. UI-06 (status bar) and 4.4 (AI Supervisor requirements) remain unchanged.



|<p>**08  Revised Implementation Roadmap**</p><p>Updated phases for v2.0 architecture</p>|
| :- |

## **Phase 1 - Core Engine + Foxglove Launch  (Weeks 1-4)**

|<p>**Goal**</p><p>Operator registers a project, clicks Run, and Foxglove opens automatically with the correct layout. All manual terminal steps are gone.</p>|
| :- |

- **Manifest v2.0:** Add foxglove.\* and commands to manifest\_parser.py and Pydantic models. Validate foxglove\_layout.json exists at registration.
- **Process manager:** subprocess spawn/kill/monitor with stdout capture. SIGINT + SIGKILL timeout.
- **Hardware pre-check:** Ping all declared hardware IPs before real-mode launch. Surface named failures in UI.
- **foxglove\_bridge:** Auto-inject and manage as subprocess. Wait for readiness signal.
- **Foxglove auto-open:** Serve layout via /foxglove/layout/{id}. Build deep-link URL. Open in new tab.
- **Platform UI:** Dashboard (project cards), workspace (header, controls, process health, status bar, command bar).
- **Milestone:** JAKA project launches from platform UI. Foxglove opens with JAKA layout. All terminals closed.

## **Phase 2 - AI Supervisor + Command Portal  (Weeks 5-8)**

|<p>**Goal**</p><p>System self-monitors. Operator triggers workflow commands from portal on tablet - no terminal.</p>|
| :- |

- **AI Supervisor:** Pipe subprocess stdout/stderr to LLM context. Claude API call on anomaly. Structured response displayed in status bar.
- **Topic health:** Per-topic timeout monitoring. E-Stop detection with immediate alert.
- **Command API:** /commands/execute and /commands/output/{id} SSE. Mode filtering. confirm: true dialog.
- **Command Web Portal:** /portal page - command grid, system log, hardware status. Tablet-optimised.
- **Milestone:** Operator triggers color\_sort from tablet portal. AI catches E-Stop, surfaces plain message.

## **Phase 3 - Browser Extension  (Weeks 9-11)**

|<p>**Goal**</p><p>Workflow commands accessible inside the Foxglove tab - zero context switching.</p>|
| :- |

- **Extension build:** Chrome Manifest V3. Sidebar React panel. Connect to /commands API.
- **Foxglove injection:** Detect Foxglove tab URL, adjust sidebar position.
- **Confirmation + output:** Modal for confirm: true commands. Last 20 lines output in sidebar.

## **Phase 4 - Multi-Project + Polish  (Weeks 12-16)**

|<p>**Goal**</p><p>Second project onboarded with zero engine changes. Platform is genuinely project-agnostic.</p>|
| :- |

- **Second project:** Different robot (e.g. UR5), different foxglove\_layout.json, different commands. Same engine.
- **Setup wizard:** GitHub URL → auto-fetch manifest → validate → register UI flow.
- **Hot-reload:** Git pull + manifest reload without platform restart.
- **Chrome Web Store:** Package and publish extension.
- **Developer guide:** How to create foxglove\_layout.json for a new project.



|<p>**09  Industry Context**</p><p>Where RoboPlatform sits in the 2026 landscape</p>|
| :- |

## **9.1  Competitive Landscape**

|**Player**|**What they solve**|**What they miss**|
| :- | :- | :- |
|Intrinsic Flowstate (Google)|Hardware-agnostic skill-based robot programming, cloud deployment. CEO compared it to Android for robotics.|Cloud-first, enterprise-scale. Generates new robot programs - does not orchestrate existing ROS 2 codebases.|
|Foxglove|Best-in-class ROS 2 visualization. $40M Series B Nov 2025. Used by NVIDIA, Amazon, Anduril.|Developer visualization tool only. No operator UX, no process lifecycle, no multi-project management.|
|NVIDIA Isaac|GPU-accelerated ROS 2, physics simulation, digital twins at manufacturing scale.|Deep infrastructure. Not an operator-facing platform.|
|Qt Robotics Framework|Production HMI runtime connected to ROS 2 via DDS. Proof-of-concept announced March 2026.|Desktop/embedded only. Single project. No orchestration layer.|
|RoboPlatform|Multi-project dashboard, manifest-driven orchestration, Foxglove integration, AI Supervisor, Command Extension.|Not yet built - but the gap is validated and real.|

## **9.2  Key Validation Points**
- **The gap is real and acknowledged:** Qt Group stated publicly in March 2026 that no unified runtime framework exists for transitioning ROS 2 projects to production-ready operator interfaces. This is exactly what RoboPlatform addresses.
- **Foxglove integration is correct:** Foxglove raised $40M, is used by the largest robotics teams in the world, and its MCAP format is now included by default in ROS 2 and NVIDIA Isaac. Building on this rather than competing with it is the right architectural bet.
- **Command Extension is novel:** No existing platform provides a browser extension for triggering ROS 2 workflow commands. The combination of Foxglove (monitoring) + Extension (commands) in a single browser tab is a new operator experience pattern.
- **Market timing:** Bain projects AI-enabled robotics solutions will unlock $70B in new market value by 2030. The HMI software market is growing at 7.8% CAGR toward $12.56B by 2035. The operator experience layer is where value is concentrating.



|<p>**10  Open Questions - v2.0**</p><p>Items requiring team alignment</p>|
| :- |

|**#**|**Question**|**Options**|**Owner**|
| :- | :- | :- | :- |
|OQ-01|Foxglove desktop vs web app|Desktop supports file:// layouts directly. Web app requires HTTP. Engine serving layout at /foxglove/layout/{id} supports both. Prefer supporting both.|Frontend lead|
|OQ-02|Extension browser support|Chrome Manifest V3 only (required for Web Store) vs. also Firefox. Start Chrome-only, add Firefox in Phase 4?|Team|
|OQ-03|Command output in extension|Last 20 lines in sidebar (simple) vs. open a Foxglove custom panel (complex, requires Foxglove extension API). Start simple.|Team|
|OQ-04|Portal authentication|v1: no auth (local network only). v2: PIN lock if tablet is shared. Decide before any public network exposure.|Platform Admin|
|OQ-05|AI Supervisor model|Claude API (claude-sonnet-4-6) for anomaly-triggered calls. Add local regex pre-filter to reduce API calls for common known errors?|Backend lead|
|OQ-06|foxglove\_layout.json versioning|When developer updates layout and pushes to git, does platform reload on next Run automatically? Needs cache invalidation strategy.|Backend lead|



|<p>**11  Appendix**</p><p>Developer checklist, quick references, related documents</p>|
| :- |

## **A.  Developer Checklist - Registering a New Project**

|**Step**|**Task**|**Output**|
| :- | :- | :- |
|1|Create roboplatform.yaml at project root. Fill all sections including foxglove and commands.|roboplatform.yaml|
|2|Run project manually once. Confirm all launch files work. Note exact readiness\_signal strings from terminal output.|Verified readiness signals|
|3|Launch foxglove\_bridge manually. Connect Foxglove. Configure panels. Export layout via File → Export Layout.|foxglove\_layout.json|
|4|Commit both roboplatform.yaml and foxglove\_layout.json to the project repo.|Git commit|
|5|Register in platform: POST /projects/register with manifest\_path. Confirm 201 Created.|Project visible in dashboard|
|6|Click Run. Verify: all nodes start, foxglove\_bridge starts, Foxglove opens with correct layout, all panels show live data.|End-to-end validated|

## **B.  foxglove\_bridge Quick Reference**
\# Install (once on platform host)

sudo apt install ros-humble-foxglove-bridge

\# Launch manually for testing

source /opt/ros/humble/setup.bash

ros2 launch foxglove\_bridge foxglove\_bridge\_launch.xml

\# Connect Foxglove web app

\# 1. Open https://app.foxglove.dev

\# 2. Connection type: Foxglove WebSocket

\# 3. URL: ws://localhost:8765

\# Foxglove desktop deep-link (auto-open with layout)

foxglove://open?ds=foxglove-websocket&ds.url=ws://localhost:8765&layoutUrl=file:///abs/path/to/foxglove\_layout.json

## **C.  Command API Quick Reference**
\# Get active project commands

curl http://localhost:8000/commands/active

\# Execute a command

curl -X POST http://localhost:8000/commands/execute \

`  `-H 'Content-Type: application/json' \

`  `-d '{"command\_id": "color\_sort"}'

\# Stream command output

curl http://localhost:8000/commands/output/{execution\_id}

\# Open Command Web Portal

\# Navigate to: http://localhost:8000/portal

## **D.  Related Documents**
- RoboPlatform SRS v1.0 (superseded by this document)
- JAKA Zu5 Visual Inspection - Developer Handover Workbook
- Foxglove Studio Documentation - https://docs.foxglove.dev
- foxglove\_bridge GitHub - https://github.com/foxglove/ros-foxglove-bridge
- ROS 2 Humble Documentation - https://docs.ros.org/en/humble
Universal Robotics Operations Platform	
