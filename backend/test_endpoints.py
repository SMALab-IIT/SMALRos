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

if __name__ == "__main__":
    print("Starting FastAPI router verification tests...")
    test_health()
    test_projects_list()
    test_project_manifest()
    test_model_upload_and_list()
    print("All endpoints verified successfully!")
