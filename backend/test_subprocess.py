import asyncio
import os
import sys

async def main():
    port = 8765
    kill_cmd = (
        "pkill -9 -f '[f]oxglove_bridge.*port.*{p}' 2>/dev/null; "
        "pkill -9 -f '[f]oxglove_bridge_launch\\.xml.*port.*{p}' 2>/dev/null; "
        "sleep 0.5"
    ).format(p=port)

    distro = "humble"
    cmd = (
        f"{kill_cmd} && "
        f"source /opt/ros/{distro}/setup.bash && "
        f"ros2 launch foxglove_bridge foxglove_bridge_launch.xml "
        f"port:={port} address:=0.0.0.0 "
        f"min_qos_depth:=1 max_qos_depth:=25 "
        f"include_hidden:=true "
        f"send_buffer_limit:=10000000"
    )
    
    print("Running:", cmd)
    proc = await asyncio.create_subprocess_exec(
        "/bin/bash", "-c", cmd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.STDOUT,
        preexec_fn=os.setsid,
    )
    
    while True:
        line_bytes = await proc.stdout.readline()
        if not line_bytes:
            break
        print(f"OUTPUT: {line_bytes.decode().rstrip()}")
    
    rc = await proc.wait()
    print("Return code:", rc)

asyncio.run(main())
