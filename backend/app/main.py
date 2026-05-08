import logging
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse

from app.config import Settings
from app.routers import projects, runtime, workflow, camera
from app.routers import simulation as sim_router
from app.routers.ws import router as ws_router
from app.services.project_registry import registry
from app.services.simulation_service import simulation_service

settings = Settings()
logger = logging.getLogger(__name__)

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(name)s] %(message)s")

# Resolve the Vite frontend dist directory (sibling of backend/)
_DIST = Path(__file__).parent.parent.parent / "roboplatform" / "dist"


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Start platform services and auto-register projects on startup."""
    # 1. Auto-register projects from manifests
    manifests_dir = settings.manifests_dir
    if manifests_dir.exists():
        for manifest_file in manifests_dir.glob("*/roboplatform.yaml"):
            project_id = manifest_file.parent.name
            try:
                registry.register(project_id, manifest_file)
                logger.info(f"Auto-registered: {project_id}")
            except Exception as e:
                logger.warning(f"Failed to register {project_id}: {e}")

    # 2. Auto-start Foxglove Bridge (sources ROS 2, launches foxglove_bridge,
    #    auto-restarts on crash). Set ROBO_BRIDGE_ENABLED=false to disable.
    await simulation_service.start()

    yield

    # Shutdown: stop the bridge cleanly
    await simulation_service.stop()


app = FastAPI(
    title="RoboPlatform Engine",
    description="Universal Robotics Operations Platform — Backend Orchestration Engine",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# --- API routes (must be registered before static files) ---
app.include_router(projects.router, prefix="/projects", tags=["projects"])
app.include_router(runtime.router, prefix="/runtime", tags=["runtime"])
app.include_router(workflow.router, prefix="/workflow", tags=["workflow"])
app.include_router(camera.router, prefix="/camera", tags=["camera"])
app.include_router(sim_router.router, prefix="/simulation", tags=["simulation"])
app.include_router(ws_router)


@app.get("/health")
async def health_check():
    return {"status": "ok", "platform": "RoboPlatform", "version": "0.1.0"}


# --- Serve React SPA ---
# Static assets (JS/CSS/images) served directly
if _DIST.exists():
    app.mount("/assets", StaticFiles(directory=_DIST / "assets"), name="assets")

    # Catch-all: any route not matched above returns index.html (SPA routing)
    @app.get("/{full_path:path}", include_in_schema=False)
    async def spa_fallback(full_path: str):
        return FileResponse(_DIST / "index.html")
else:
    logger.warning(
        f"Frontend dist not found at {_DIST}. "
        "Run `npm run build` inside roboplatform/ to enable the UI."
    )
