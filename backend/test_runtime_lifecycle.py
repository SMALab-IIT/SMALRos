import time
import requests
import subprocess
import sys

def check_running_processes(patterns):
    """Check if any running processes match the given patterns."""
    found = []
    try:
        output = subprocess.check_output(["ps", "aux"]).decode("utf-8", errors="replace")
        for line in output.splitlines():
            for pattern in patterns:
                if pattern in line and "grep" not in line and "test_runtime_lifecycle" not in line:
                    found.append((pattern, line))
    except Exception as e:
        print("Failed to run ps aux:", e)
    return found

def main():
    base_url = "http://localhost:8000"
    project_id = "jaka_iit_logo"

    # Ensure project is stopped first
    print("Stopping any existing runtime for project...")
    try:
        requests.post(f"{base_url}/runtime/stop", json={"project_id": project_id})
    except Exception:
        pass

    time.sleep(1)

    print("Starting project in simulation mode...")
    start_resp = requests.post(
        f"{base_url}/runtime/start",
        json={"project_id": project_id, "mode": "simulation", "confirmed_real_mode": False}
    )
    print("Start response status:", start_resp.status_code)
    print("Start response body:", start_resp.json())
    assert start_resp.status_code == 200

    time.sleep(2)

    # Check status
    status_resp = requests.get(f"{base_url}/runtime/status")
    print("Status response:", status_resp.json())

    # Check running processes
    patterns = ["jaka_visual_inspection", "simulation.launch.py"]
    running = check_running_processes(patterns)
    print(f"Running processes during simulation: {len(running)}")
    for pat, line in running:
        print(f"  - [{pat}] {line[:120]}")

    # Trigger a workflow
    workflow_label = "Run IIT Logo (Confirm Y)"
    print(f"Executing workflow: {workflow_label}...")
    wf_resp = requests.post(f"{base_url}/workflow/{requests.utils.quote(workflow_label)}/execute")
    print("Workflow response status:", wf_resp.status_code)
    print("Workflow response body:", wf_resp.json())
    assert wf_resp.status_code == 200

    time.sleep(2)

    # Check that workflow process is running
    wf_patterns = ["iit_logo_safety_demo.py"]
    running_wf = check_running_processes(wf_patterns)
    print(f"Running workflow processes: {len(running_wf)}")
    for pat, line in running_wf:
        print(f"  - [{pat}] {line[:120]}")
    # We expect the workflow to be running since it confirmation prompt (stdin) or executes
    assert len(running_wf) > 0, "Workflow process did not start!"

    # Stop the project and ensure cleanup
    print("Testing Emergency Halt command...")
    halt_resp = requests.post(f"{base_url}/runtime/command", json={"command": "emergency_halt", "project_id": project_id})
    print("Halt response status:", halt_resp.status_code)
    print("Halt response body:", halt_resp.json())
    assert halt_resp.status_code == 200
    assert halt_resp.json()["safety_state"] == "emergency_halted"

    # Check for leaked ros2 service call processes
    halt_patterns = ["ros2 service call"]
    running_halt = check_running_processes(halt_patterns)
    print(f"Running halt/service call processes: {len(running_halt)}")
    for pat, line in running_halt:
        print(f"  - [{pat}] {line[:120]}")

    print("Stopping project...")
    stop_resp = requests.post(f"{base_url}/runtime/stop", json={"project_id": project_id})
    print("Stop response status:", stop_resp.status_code)
    print("Stop response body:", stop_resp.json())
    assert stop_resp.status_code == 200

    time.sleep(3)

    # Verify that everything is cleaned up
    all_patterns = patterns + wf_patterns + halt_patterns
    leaked = check_running_processes(all_patterns)
    if leaked:
        print("✗ Leak detected! The following processes are still running:")
        for pat, line in leaked:
            print(f"  - [{pat}] {line[:120]}")
        sys.exit(1)
    else:
        print("✓ Success! All processes cleaned up cleanly. No leaks detected.")

if __name__ == "__main__":
    main()
