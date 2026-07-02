import asyncio
import websockets

async def test_ws():
    try:
        async with websockets.connect("ws://localhost:8000/simulation/ws/foxglove", subprotocols=["foxglove.websocket.v1"]) as ws:
            print("Connected!")
            msg = await ws.recv()
            print("Received:", msg[:100])
    except Exception as e:
        print("Error:", e)

asyncio.run(test_ws())
