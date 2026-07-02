import asyncio
import websockets
import json

async def test_foxglove_no_protocol():
    print("Testing /simulation/ws/foxglove proxy with NO subprotocol...")
    try:
        async with websockets.connect(
            "ws://localhost:8000/simulation/ws/foxglove"
        ) as ws:
            print("Connected to Foxglove Proxy WebSocket!")
            msg = await ws.recv()
            if isinstance(msg, bytes):
                print(f"Received bytes of length {len(msg)}")
            else:
                data = json.loads(msg)
                print("Received packet:", data)
            print("✓ Success!")
    except Exception as e:
        print("✗ Failed:", e)

if __name__ == "__main__":
    asyncio.run(test_foxglove_no_protocol())
