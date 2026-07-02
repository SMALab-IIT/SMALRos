import asyncio
import websockets
import json

async def test_telemetry():
    print("Testing /ws/telemetry...")
    try:
        async with websockets.connect("ws://localhost:8000/ws/telemetry") as ws:
            print("Connected to telemetry WebSocket!")
            # Receive 3 messages to verify data flows
            for i in range(3):
                msg = await ws.recv()
                data = json.loads(msg)
                print(f"Message {i+1} received: {data}")
                assert "joints" in data
                assert "safety_state" in data
            print("✓ Telemetry WebSocket test passed.")
    except Exception as e:
        print("✗ Telemetry WebSocket failed:", e)

async def test_camera():
    print("Testing /camera/ws...")
    try:
        async with websockets.connect("ws://localhost:8000/camera/ws") as ws:
            print("Connected to camera WebSocket!")
            # Receive 3 messages to verify data flows
            for i in range(3):
                msg = await ws.recv()
                data = json.loads(msg)
                assert "frame" in data
                # base64 frame data should be present (either placeholder or real feed)
                frame_preview = data["frame"][:50] + "..." if data["frame"] else "None"
                print(f"Message {i+1} received: frame of length {len(data['frame'])} ({frame_preview})")
            print("✓ Camera WebSocket test passed.")
    except Exception as e:
        print("✗ Camera WebSocket failed:", e)

async def main():
    await test_telemetry()
    await test_camera()

if __name__ == "__main__":
    asyncio.run(main())
