import asyncio
import websockets

async def test_ws():
    try:
        async with websockets.connect("ws://localhost:8765", subprotocols=["foxglove.websocket.v1"]) as ws:
            print("Connected v1!")
    except Exception as e:
        print("Error v1:", e)
        
    try:
        async with websockets.connect("ws://localhost:8765", subprotocols=["foxglove.sdk.v1"]) as ws:
            print("Connected sdk.v1!")
    except Exception as e:
        print("Error sdk.v1:", e)

asyncio.run(test_ws())
