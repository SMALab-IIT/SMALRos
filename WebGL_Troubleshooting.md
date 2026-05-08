# Why is Foxglove Studio Showing "Error creating WebGL context"?

You successfully launched the backend, the ROS 2 simulation, and the Foxglove Bridge. The logs you provided show that Foxglove Studio in your browser **successfully connected** to the WebSocket and even started subscribing to topics (like `/camera/image_raw` and `/tf`). 

The architecture we built is working perfectly! However, you are running into a **browser graphics issue**, not a robotics/backend issue.

## Why did it "work" for me but fail for you?

When my automated browser subagent tested the platform, it verified that:
1. The new tab opened automatically.
2. The WebSocket connection was established (status turned to "connected").
3. The DOM loaded the Foxglove UI.

My subagent runs in a headless environment. It doesn't have a physical monitor or a GPU, so it doesn't attempt to visually render the 3D WebGL canvas—it just reads the underlying data stream. Because the data stream (telemetry) was flowing perfectly, my test reported a success. 

When *you* opened it in your physical Chrome browser on Ubuntu, Chrome attempted to use your computer's Graphics Card (GPU) to draw the 3D scene, and the GPU/Chrome combination rejected it.

## What causes "Error creating WebGL context"?

This is a well-known issue with Google Chrome running on Ubuntu/Linux. It happens when Chrome cannot access your GPU to render 3D graphics. This usually occurs because of one of the following reasons:

1. **Hardware Acceleration is Disabled:** Chrome has hardware acceleration turned off in its settings.
2. **GPU Driver Issues:** You are using proprietary NVIDIA drivers on Linux, and Chrome has blocklisted them, or the driver crashed.
3. **Wayland vs. X11:** You are running Ubuntu on Wayland, and Chrome is struggling to hook into the WebGL renderer.
4. **Virtual Machines/VNC:** If you are running Ubuntu inside a VM or accessing it via Remote Desktop (XRDP/VNC), the virtual display adapter does not support WebGL.

## How to Fix It

### 1. Enable Hardware Acceleration in Chrome
1. Open Chrome and go to `chrome://settings/system`.
2. Ensure **"Use graphics acceleration when available"** is toggled **ON**.
3. Relaunch Chrome.

### 2. Force WebGL via Chrome Flags
If hardware acceleration is already on, Chrome might be artificially blocking your Linux GPU.
1. Go to `chrome://flags/` in your browser.
2. Search for **"Override software rendering list"**.
3. Set it to **Enabled**.
4. Search for **"WebGL Draft Extensions"** and enable it.
5. Search for **"Choose ANGLE graphics backend"** and try changing it to `OpenGL` or `Vulkan`.
6. Relaunch Chrome.

### 3. Launch Chrome with GPU Flags
If you are running Chrome from the terminal, you can force it to ignore the blocklist:
```bash
google-chrome --ignore-gpu-blocklist --enable-webgl
```

### 4. Test WebGL Support
To verify if your browser can render WebGL at all, visit: [https://get.webgl.org/](https://get.webgl.org/). 
If this page shows a spinning cube, Foxglove will work. If it shows an error, your Linux graphics drivers need to be updated.
