import asyncio
import websockets
import json

async def test_telemetry():
    try:
        async with websockets.connect("ws://localhost:8000/ws/telemetry") as ws:
            print("Connected to telemetry!")
            # Receive a couple of frames to let the subscriber receive ROS2 topics
            for i in range(5):
                msg = await ws.recv()
                data = json.loads(msg)
                print(f"\n--- Frame {i+1} ---")
                print("Joints:", [round(j, 3) for j in data.get("joints", [])])
                print("TF links count:", len(data.get("tf", {})))
                desc = data.get("robotDescription", "")
                print("Robot Description URDF size:", len(desc))
                if desc:
                    print("Robot Description type:", "Live /robot_description" if "jaka_zu5" in desc else "Fallback")
                await asyncio.sleep(0.5)
    except Exception as e:
        print("Error:", e)

asyncio.run(test_telemetry())
