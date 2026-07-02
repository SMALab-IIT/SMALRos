import logging
import os
import random
from contextlib import asynccontextmanager
from pathlib import Path

# Select a random ROS_DOMAIN_ID between 1 and 230 on fresh startup to avoid shared local wifi interference
if "ROS_DOMAIN_ID" not in os.environ:
    os.environ["ROS_DOMAIN_ID"] = str(random.randint(1, 230))

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse

from app.config import Settings
from app.routers import projects, runtime, workflow, camera, models, packages
from app.routers import simulation as sim_router
from app.routers.ws import router as ws_router
from app.services.project_registry import registry

settings = Settings()
logger = logging.getLogger(__name__)

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(name)s] %(message)s")
logger.info(f"ROS_DOMAIN_ID initialized to: {os.environ['ROS_DOMAIN_ID']}")

# Resolve the Flutter Web PWA build directory
_DIST = Path(__file__).parent.parent.parent / "roboplatform_flutter" / "build" / "web"


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Start platform services and auto-register projects on startup."""
    # 1. Cleanup stale nodes on startup
    from app.engine.process_manager import ProcessManager
    try:
        pm = ProcessManager(workspace_path="~")
        await pm._kill_stale_ros2_nodes()
    except Exception as e:
        logger.warning(f"Failed to clean stale nodes on startup: {e}")

    # 2. Auto-register projects from manifests
    manifests_dir = settings.manifests_dir
    if manifests_dir.exists():
        for manifest_file in manifests_dir.glob("*/roboplatform.yaml"):
            project_id = manifest_file.parent.name
            try:
                registry.register(project_id, manifest_file)
                logger.info(f"Auto-registered: {project_id}")
            except Exception as e:
                logger.warning(f"Failed to register {project_id}: {e}")

    # 3. Start Foxglove Bridge automatically
    from app.services.simulation_service import simulation_service
    try:
        await simulation_service.start()
    except Exception as e:
        logger.warning(f"Failed to start simulation service on startup: {e}")

    yield

    # 4. Cleanup active session processes and simulation service on shutdown
    try:
        from app.services.runtime_service import runtime_service
        if runtime_service.active_session:
            logger.info("Lifespan shutdown: stopping active runtime session...")
            await runtime_service.active_session.stop()
    except Exception as e:
        logger.warning(f"Failed to stop active session on shutdown: {e}")

    try:
        await simulation_service.stop()
    except Exception as e:
        logger.warning(f"Failed to stop simulation service on shutdown: {e}")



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

# Ensure data/models exists and serve it statically
models_dir = Path(__file__).parent.parent / "data" / "models"
models_dir.mkdir(parents=True, exist_ok=True)
app.mount("/static/models", StaticFiles(directory=models_dir, follow_symlink=True), name="static_models")

# --- API routes (must be registered before static files) ---
app.include_router(projects.router, prefix="/projects", tags=["projects"])
app.include_router(runtime.router, prefix="/runtime", tags=["runtime"])
app.include_router(workflow.router, prefix="/workflow", tags=["workflow"])
app.include_router(camera.router, prefix="/camera", tags=["camera"])
app.include_router(sim_router.router, prefix="/simulation", tags=["simulation"])
app.include_router(models.router, prefix="/models", tags=["models"])
app.include_router(packages.router, prefix="/api/packages", tags=["packages"])
app.include_router(ws_router)


@app.get("/health")
async def health_check():
    return {"status": "ok", "platform": "RoboPlatform", "version": "0.1.0"}


# --- Serve Flutter PWA SPA ---
if _DIST.exists():
    class SPAStaticFiles(StaticFiles):
        async def get_response(self, path: str, scope):
            try:
                return await super().get_response(path, scope)
            except (HTTPException, Exception) as e:
                # If path has a file extension, raise the 404/exception rather than index.html
                if "." in path.split("/")[-1]:
                    raise e
                return await super().get_response("index.html", scope)

    app.mount("/", SPAStaticFiles(directory=_DIST, html=True), name="frontend")
else:
    logger.warning(
        f"Frontend dist not found at {_DIST}. "
        "Run `flutter build web` inside roboplatform_flutter/ to enable the UI."
    )
