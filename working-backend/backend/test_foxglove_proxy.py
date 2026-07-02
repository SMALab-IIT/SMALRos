import asyncio
import websockets
import json

async def test_foxglove_proxy():
    print("Testing /simulation/ws/foxglove proxy...")
    try:
        # Connecting with the foxglove.websocket.v1 subprotocol
        async with websockets.connect(
            "ws://localhost:8000/simulation/ws/foxglove",
            subprotocols=["foxglove.websocket.v1"]
        ) as ws:
            print("Connected to Foxglove Proxy WebSocket!")
            
            # The Foxglove Bridge should immediately send a serverInfo packet
            msg = await ws.recv()
            if isinstance(msg, bytes):
                print(f"Received bytes of length {len(msg)}")
            else:
                data = json.loads(msg)
                print("Received serverInfo packet:", data)
                assert data["op"] == "serverInfo"
                
            # Let's receive the advertise channels packet too
            msg2 = await ws.recv()
            if isinstance(msg2, bytes):
                print(f"Received bytes of length {len(msg2)}")
            else:
                data2 = json.loads(msg2)
                print(f"Received {data2['op']} packet with {len(data2.get('channels', []))} channels!")
                
            print("✓ Foxglove Proxy WebSocket test passed.")
    except Exception as e:
        print("✗ Foxglove Proxy WebSocket failed:", e)

if __name__ == "__main__":
    asyncio.run(test_foxglove_proxy())
