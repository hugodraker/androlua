# AndroLua

> A Lua scripting environment for Android with a built-in IDE and socket networking support (`hugodraker/androlua`).

> **Note:** This `README.md` was generated without direct access to the repository's source tree or commit history. Please verify project-specific paths, build commands, Lua/LuaJava versions, and license details before publishing.

## Overview

**AndroLua** enables writing, editing, and running Lua scripts directly on Android devices with access to Android APIs (typically via LuaJava bridges). It includes an integrated IDE for on-device development and supports opening network sockets for communication, prototyping, or lightweight Lua-driven Android apps.

## Features

* **Built-in IDE:** Write, edit, and run Lua scripts directly on your Android device without needing a desktop setup.

* **Socket Support:** Allows opening TCP/UDP sockets from Lua scripts for client/server networking, remote debugging, or local IPC.

* **Android/Java API Bridge:** Interact with Android/Java APIs from Lua (update to reflect your actual bindings).

* **Rapid Prototyping:** Test changes immediately on-device without a traditional Gradle/Java rebuild cycle (if applicable).

* **Project Packaging:** APK export support (if implemented in this fork).

## Requirements

* **Android SDK** & **Android NDK** (for building native Lua/LuaJava libraries from source)

* **JDK** and **Gradle** (or your IDE's Android build toolchain)

* **Git**

## Getting Started

### Clone the Repository

```bash
git clone https://github.com/hugodraker/androlua.git
cd androlua
```

### Building

Update the commands below to match the repository's actual layout (e.g., Gradle multi-module project vs. `ndk-build` / `CMake`):

```bash
# Example: Gradle build
./gradlew assembleDebug

# Example: Native library build (if applicable)
# ndk-build
```

## Usage

1. Install the debug or release APK on a device/emulator (or open the project in Android Studio).

2. Open the **built-in IDE** to create, load, or edit a Lua script (e.g., `main.lua`).

3. Execute the script and inspect output or errors via the in-app console or Logcat.

## Example Scripts

Below are templates illustrating the core capabilities—replace the API calls or imports with the exact ones supported by this fork.

### 1. Hello World (Basic Output)

A minimal sanity-check script to confirm the Lua runtime and console output are working inside the built-in IDE.

```lua
-- Basic output inside the AndroLua console
print("Hello from AndroLua!")
```

### 2. Socket Client Example (Networking)

Demonstrates opening a TCP socket from Lua to connect to a remote or local server, send a message, and read a response. *(Verify the socket module name used by this fork, e.g., `socket` from LuaSocket.)*

```lua
-- Example using LuaSocket-style API
local socket = require("socket")

local host, port = "127.0.0.1", 8080
local tcp = assert(socket.tcp())
tcp:settimeout(5)

local ok, err = tcp:connect(host, port)
if ok then
    tcp:send("Hello from AndroLua socket!\n")
    local response, recv_err = tcp:receive("*l")
    print("Response:", response or recv_err)
    tcp:close()
else
    print("Connection failed:", err)
end
```

### 3. Android UI / Toast Example (Java Bridge)

Shows how a script can interact with the Android environment via LuaJava bindings (update class/method helpers to match your build).

```lua
-- Example placeholder for LuaJava Android interaction
-- activity.runOnUiThread(function() ... end)
print("Ready to invoke Android APIs from Lua.")
```

## Project Structure

```text
androlua/
├── app/            # Android application, built-in IDE / UI (if applicable)
├── jni/            # Native Lua / LuaJava / socket sources (if applicable)
├── libs/           # Prebuilt libraries or jars (if applicable)
└── README.md
```

## Contributing

Contributions, bug reports, and pull requests are welcome. Please open an issue first to discuss major changes or architecture updates.

## License

Specify the repository's license here (for example, MIT, Apache-2.0, or GPL), and include a `LICENSE` file.
