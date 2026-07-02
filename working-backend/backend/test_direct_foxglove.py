import asyncio
import websockets

async def test_direct():
    print("Connecting directly to Foxglove Bridge on 8765...")
    try:
        # Let's try to connect without specifying any subprotocol, and see what is negotiated
        async with websockets.connect(
            "ws://localhost:8765",
            subprotocols=["foxglove.websocket.v1", "foxglove.sdk.v1"]
        ) as ws:
            print("Connected directly!")
            print("Negotiated subprotocol:", ws.subprotocol)
            msg = await ws.recv()
            print("Received direct message length:", len(msg))
            if isinstance(msg, str):
                print("Content:", msg[:200])
            else:
                print("Bytes content (first 50 bytes):", msg[:50])
    except Exception as e:
        print("Direct connection failed:", e)

if __name__ == "__main__":
    asyncio.run(test_direct())
