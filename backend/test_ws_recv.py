import asyncio
import websockets
import json

async def test_ws():
    try:
        async with websockets.connect("ws://localhost:8765", subprotocols=["foxglove.sdk.v1"]) as ws:
            print("Connected sdk.v1!")
            msg = await ws.recv()
            if isinstance(msg, bytes):
                print("Received bytes:", len(msg))
                # Try parsing as JSON anyway
                try:
                    print("JSON:", json.loads(msg))
                except Exception as e:
                    print("Not JSON")
            else:
                print("Received text:", msg[:100])
            
            # Send a subscribe request matching foxglove.websocket.v1
            sub_msg = {"op": "subscribe", "subscriptions": [{"id": 1, "topic": "/tf"}]}
            await ws.send(json.dumps(sub_msg))
            msg = await ws.recv()
            print("Response:", type(msg))
    except Exception as e:
        print("Error:", e)

asyncio.run(test_ws())
