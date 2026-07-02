"""
Simulation viewer endpoint for Gazebo Fortress + ROS 2 Humble.

Returns the Foxglove Studio web URL pre-configured to connect to
the Foxglove Bridge WebSocket managed automatically by SimulationService.

The Foxglove Bridge is proxied through FastAPI at /ws/foxglove so that
everything flows through a single port — required for HTTPS dev tunnels.

Close codes used by the proxy:
  4503 — Bridge is starting up (was stopped for a project run). Clients should
          back off for at least 15 s before retrying.
  1011 — Unexpected bridge-side error / bridge not started yet.
"""

import asyncio
import logging
from urllib.parse import urlencode

import websockets.client
import websockets.exceptions
from fastapi import APIRouter, Request, WebSocket, WebSocketDisconnect
from app.config import Settings
from app.services.runtime_service import runtime_service

router = APIRouter()
_settings = Settings()
logger = logging.getLogger(__name__)


@router.websocket("/ws/foxglove")
async def foxglove_ws_proxy(websocket: WebSocket):
    """
    Transparent WebSocket proxy: browser <-> FastAPI <-> local Foxglove Bridge.

    Routes Foxglove traffic through the same port as the rest of the app,
    so it works through any HTTPS tunnel or reverse proxy without extra ports.

    Acts as a subprotocol translator: Foxglove Studio sends
    "foxglove.websocket.v1" but foxglove_bridge >=3.x expects "foxglove.sdk.v1".
    """
    port = _settings.gazebo_port
    bridge_uri = f"ws://127.0.0.1:{port}"

    # Accept with whatever subprotocol the browser requests (Foxglove Studio
    # sends "foxglove.websocket.v1"; newer clients may send "foxglove.sdk.v1").
    # We echo it back so the browser handshake succeeds, and independently
    # negotiate "foxglove.sdk.v1" with the bridge.
    requested = None
    for header_name in ("sec-websocket-protocol",):
        val = websocket.headers.get(header_name)
        if val:
            requested = val.split(",")[0].strip()
            break
    await websocket.accept(subprotocol=requested)

    try:
        async with websockets.client.connect(
            bridge_uri,
            subprotocols=["foxglove.sdk.v1"],
            open_timeout=5,
            max_size=None,
        ) as bridge:

            async def browser_to_bridge():
                try:
                    while True:
                        data = await websocket.receive()
                        if data.get("text") is not None:
                            await bridge.send(data["text"])
                        elif data.get("bytes") is not None:
                            await bridge.send(data["bytes"])
                except Exception:
                    pass
                finally:
                    # Close bridge to signal the bridge_to_browser coroutine to exit
                    try:
                        await bridge.close()
                    except Exception:
                        pass

            async def bridge_to_browser():
                try:
                    async for message in bridge:
                        if isinstance(message, str):
                            await websocket.send_text(message)
                        else:
                            await websocket.send_bytes(message)
                except (WebSocketDisconnect, websockets.exceptions.ConnectionClosed):
                    pass
                except RuntimeError as e:
                    # Ignore ASGI unexpected message warnings on quick tab closes
                    if "websocket.send" not in str(e):
                        logger.warning(f"Bridge to browser runtime error: {e}")
                except Exception as e:
                    logger.debug(f"Bridge to browser closed: {e}")
                finally:
                    # Close client websocket to signal browser_to_bridge to exit
                    try:
                        await websocket.close()
                    except Exception:
                        pass

            await asyncio.gather(browser_to_bridge(), bridge_to_browser(), return_exceptions=True)

    except (websockets.exceptions.WebSocketException, OSError) as e:
        # Determine whether the bridge is intentionally starting up so the client
        # can apply a longer backoff instead of hammering the proxy every 5 s.
        from app.services.simulation_service import simulation_service as _sim_svc
        _status = _sim_svc.bridge_status  # 'stopped' | 'starting' | 'running' | 'error'
        if _status in ("starting", "stopped"):
            # 4503 = custom "bridge starting soon, please back off" signal
            close_code = 4503
            close_reason = f"Bridge {_status} — retry in 15 s"
        else:
            close_code = 1011
            close_reason = "Bridge unavailable"
        logger.warning(f"[foxglove_proxy] Bridge not reachable ({_status}): {e}")
        try:
            await websocket.close(code=close_code, reason=close_reason)
        except Exception:
            pass
    except WebSocketDisconnect:
        pass
    except Exception as e:
        logger.warning(f"[foxglove_proxy] Closed: {e}", exc_info=True)
        try:
            await websocket.close(code=1011, reason="Closed due to error")
        except Exception:
            pass


@router.get("/viewer")
async def get_sim_viewer_url(request: Request):
    """
    Return the Foxglove Studio URL and current bridge status.

    The WebSocket path is /ws/foxglove (proxied through this server) so it
    works over any tunnel without needing a separate port forwarded.
    """
    # Build the WS URL using the same host:port the browser used, so it
    # works on localhost, LAN IP, and HTTPS dev tunnels.
    scheme = request.headers.get("x-forwarded-proto", request.url.scheme)
    ws_scheme = "wss" if scheme == "https" else "ws"
    host = request.headers.get("x-forwarded-host", request.headers.get("host", "localhost"))
    if host.startswith("0.0.0.0"):
        host = host.replace("0.0.0.0", "localhost")
    ws_url = f"{ws_scheme}://{host}/simulation/ws/foxglove"

    params = urlencode({
        "ds": "foxglove-websocket",
        "ds.url": ws_url,
    })
    studio_url = f"https://app.foxglove.dev/~/view?{params}"
    direct_params = urlencode({
        "ds": "foxglove-websocket",
        "ds.url": f"ws://localhost:{_settings.gazebo_port}",
    })

    from app.services.simulation_service import simulation_service
    bridge_status = simulation_service.bridge_status
    bridge_pid = simulation_service.pid
    bridge_error = simulation_service.error

    status = runtime_service.get_status()
    if status and status.state != "idle":
        if status.state == "starting":
            bridge_status = "starting"
        elif status.state == "error":
            bridge_status = "error"
            bridge_error = status.error_message
        else:
            for p in status.processes:
                if p.role == "foxglove_bridge":
                    bridge_status = p.state
                    bridge_pid = p.pid
                    if p.state in ("error", "crashed"):
                        bridge_error = "Foxglove Bridge process crashed"
                    break

    return {
        "url": studio_url,
        "ws_url": ws_url,
        "host": host,
        "port": _settings.gazebo_port,
        "bridge_status": bridge_status,
        "bridge_pid": bridge_pid,
        "bridge_error": bridge_error,
    }


@router.post("/bridge/restart")
async def restart_bridge():
    """Force-restart the Foxglove Bridge (e.g. after a ROS 2 crash)."""
    return {"message": "Foxglove Bridge is now managed automatically by the project lifecycle.", "bridge_status": "managed"}
