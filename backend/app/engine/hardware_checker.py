"""Hardware Checker — validates network reachability of declared hardware."""

from __future__ import annotations

import asyncio
import logging
from dataclasses import dataclass

from app.config import Settings
from app.models.project import HardwareDevice

logger = logging.getLogger(__name__)
settings = Settings()


@dataclass
class PingResult:
    device_id: str
    ip: str
    label: str
    reachable: bool
    latency_ms: float | None = None


async def ping_device(device: HardwareDevice) -> PingResult:
    """Ping a single hardware device."""
    try:
        proc = await asyncio.create_subprocess_exec(
            "ping", "-c", "1", "-W", str(settings.ping_timeout_sec), device.ip,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout, _ = await proc.communicate()

        reachable = proc.returncode == 0
        latency = None

        if reachable:
            # Parse latency from ping output
            output = stdout.decode()
            for line in output.split("\n"):
                if "time=" in line:
                    try:
                        latency = float(line.split("time=")[1].split(" ")[0])
                    except (IndexError, ValueError):
                        pass
                    break

        return PingResult(
            device_id=device.id,
            ip=device.ip,
            label=device.label,
            reachable=reachable,
            latency_ms=latency,
        )
    except Exception as e:
        logger.error(f"Ping failed for {device.label} ({device.ip}): {e}")
        return PingResult(
            device_id=device.id,
            ip=device.ip,
            label=device.label,
            reachable=False,
        )


async def check_all_hardware(devices: list[HardwareDevice]) -> list[PingResult]:
    """Ping all hardware devices concurrently."""
    tasks = [ping_device(device) for device in devices]
    return await asyncio.gather(*tasks)


def format_hardware_error(results: list[PingResult]) -> str | None:
    """Return a human-readable error if any device is unreachable, or None if all OK."""
    unreachable = [r for r in results if not r.reachable]
    if not unreachable:
        return None

    names = ", ".join(f"{r.label} ({r.ip})" for r in unreachable)
    return f"Hardware unreachable: {names}"
