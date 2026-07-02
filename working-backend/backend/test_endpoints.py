# backend/test_endpoints.py

import os
import io
import shutil
from pathlib import Path
from fastapi.testclient import TestClient

# Adjust python path to find app module
import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from app.main import app

def test_health():
    with TestClient(app) as client:
        response = client.get("/health")
        assert response.status_code == 200
        assert response.json()["status"] == "ok"
        print("✓ Health check endpoint verified")

def test_projects_list():
    with TestClient(app) as client:
        response = client.get("/projects")
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
        print(f"✓ Projects list endpoint verified. Found {len(data)} projects.")
        for p in data:
            print(f"  - Project: {p.get('name')} (ID: {p.get('id')}), Status: {p.get('status')}")

def test_project_manifest():
    with TestClient(app) as client:
        response = client.get("/projects")
        assert response.status_code == 200
        projects = response.json()
        if projects:
            proj_id = projects[0]["id"]
            resp_details = client.get(f"/projects/{proj_id}")
            assert resp_details.status_code == 200
            print(f"✓ Project details for '{proj_id}' verified.")

            resp_manifest = client.get(f"/projects/{proj_id}/manifest")
            assert resp_manifest.status_code == 200
            manifest_data = resp_manifest.json()
            assert "project" in manifest_data
            assert "safety" in manifest_data
            print(f"✓ Manifest for '{proj_id}' verified successfully.")
        else:
            print("⚠ No projects found to test manifest details.")

def test_model_upload_and_list():
    with TestClient(app) as client:
        # Construct a fake GLB file content
        fake_glb_content = b"glTF\x02\x00\x00\x00\x0c\x00\x00\x00"
        file_payload = ("test_link.glb", io.BytesIO(fake_glb_content), "application/octet-stream")
        
        # Upload model
        form_data = {
            "category": "robot",
            "name": "test_robot_model"
        }
        
        response = client.post(
            "/models/upload",
            data=form_data,
            files={"file": file_payload}
        )
        
        assert response.status_code == 200
        res_json = response.json()
        assert res_json["status"] == "success"
        assert res_json["category"] == "robot"
        assert res_json["name"] == "test_robot_model"
        print("✓ Model upload endpoint verified successfully.")

        # Check listing
        response_list = client.get("/models")
        assert response_list.status_code == 200
        models = response_list.json()
        found = False
        for m in models:
            if m["name"] == "test_robot_model" and m["filename"] == "test_link.glb":
                found = True
                break
        assert found, "Uploaded model was not found in the list of models"
        print("✓ Model list endpoint verified and successfully contains uploaded model.")

    # Clean up uploaded test model
    models_dir = Path(__file__).parent / "data" / "models" / "robot" / "test_robot_model"
    if models_dir.exists():
        shutil.rmtree(models_dir)
        print("✓ Cleaned up uploaded test model directory.")

def test_packages_route():
    with TestClient(app) as client:
        # Test default static fallback
        response = client.get("/api/packages/jaka_zu5_description/Link_0.glb")
        assert response.status_code == 200
        # Check that it's a valid GLB/gltf file
        assert len(response.content) > 0
        print("✓ Packages route verified successfully (static fallback Link_0.glb).")

        # Test general models fallback
        response_gripper = client.get("/api/packages/onrobot_description/base_link.glb")
        assert response_gripper.status_code == 200
        assert len(response_gripper.content) > 0
        print("✓ Packages route verified successfully (general models fallback base_link.glb).")

        # Test non-existent file
        response_nonexistent = client.get("/api/packages/nonexistent_package/file.glb")
        assert response_nonexistent.status_code == 404
        print("✓ Packages route 404 for nonexistent files verified.")

def test_telemetry_ws():
    with TestClient(app) as client:
        with client.websocket_connect("/ws/telemetry") as websocket:
            data = websocket.receive_json()
            assert "joints" in data
            assert "joint_names" in data
            assert "safety_state" in data
            assert len(data["joint_names"]) == 6
            assert data["joint_names"] == ["joint1", "joint2", "joint3", "joint4", "joint5", "joint6"]
            print("✓ Telemetry WebSocket with joint_names verified successfully.")

if __name__ == "__main__":
    print("Starting FastAPI router verification tests...")
    test_health()
    test_projects_list()
    test_project_manifest()
    test_model_upload_and_list()
    test_packages_route()
    test_telemetry_ws()
    print("All endpoints verified successfully!")
