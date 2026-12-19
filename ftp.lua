-- ============================================================================
-- AndroLua Native Java-Socket FTP Server (Pure Lua + Android UI)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open AndroLua onscreen to use the FTP Server", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local ScrollView          = luajava.bindClass("android.widget.ScrollView")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local TextView            = luajava.bindClass("android.widget.TextView")
local Button              = luajava.bindClass("android.widget.Button")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")
local Thread              = luajava.bindClass("java.lang.Thread")

local ServerSocket        = luajava.bindClass("java.net.ServerSocket")
local Socket              = luajava.bindClass("java.net.Socket")
local BufferedReader      = luajava.bindClass("java.io.BufferedReader")
local InputStreamReader   = luajava.bindClass("java.io.InputStreamReader")
local PrintWriter         = luajava.bindClass("java.io.PrintWriter")
local FileInputStream     = luajava.bindClass("java.io.FileInputStream")
local FileOutputStream    = luajava.bindClass("java.io.FileOutputStream")
local File                = luajava.bindClass("java.io.File")

-- ============================================================================
-- Server Configuration
-- ============================================================================
local FTP_PORT = 2121
local rootDir = sdcard_dir() or "."
mkdirs(rootDir)

local serverRunning = false
local serverThread = nil

-- ============================================================================
-- FTP Client Handler (Using Java Sockets & Streams)
-- ============================================================================
local function handleClient(clientSocket)
    local ok, err = pcall(function()
        clientSocket:setSoTimeout(60000)
        local input = luajava.new(BufferedReader, luajava.new(InputStreamReader, clientSocket:getInputStream()))
        local output = luajava.new(PrintWriter, clientSocket:getOutputStream(), true)

        output:println("220 AndroLua Java FTP Server Ready.")

        local currentDir = "/"
        local passiveServer = nil
        local passivePort = nil
        local transferType = "A"

        local function resolvePath(vpath)
            if not vpath or vpath == "" then vpath = "." end
            if vpath:sub(1, 1) ~= "/" then
                if currentDir == "/" then
                    vpath = "/" .. vpath
                else
                    vpath = currentDir .. "/" .. vpath
                end
            end
            vpath = vpath:gsub("//+", "/")
            local physical = rootDir .. vpath
            return vpath, physical
        end

        while serverRunning do
            local line = input:readLine()
            if not line then break end
            
            line = line:gsub("[\r\n]+", "")
            log("FTP REQ: " .. line)

            local cmd, arg = line:match("^([A-Z]+)%s*(.*)$")
            if not cmd then cmd = line:upper() end

            if cmd == "USER" then
                output:println("331 Guest login ok, send password.")
            elseif cmd == "PASS" then
                output:println("230 User logged in.")
            elseif cmd == "SYST" then
                output:println("215 UNIX Type: L8")
            elseif cmd == "FEAT" then
                output:println("211-Features:")
                output:println(" PASV")
                output:println(" TYPE I,A")
                output:println(" SIZE")
                output:println("211 End")
            elseif cmd == "PWD" then
                output:println('257 "' .. currentDir .. '" is current directory.')
            elseif cmd == "CWD" then
                if arg == "" or arg == "." then
                    output:println("250 Directory changed.")
                elseif arg == ".." then
                    local parent = currentDir:match("^(.*)/[^/]+$")
                    currentDir = (parent == "" or not parent) and "/" or parent
                    output:println("250 Directory changed to " .. currentDir)
                else
                    local _, physical = resolvePath(arg)
                    local f = luajava.new(File, physical)
                    if f:exists() and f:isDirectory() then
                        currentDir, _ = resolvePath(arg)
                        output:println("250 Directory changed to " .. currentDir)
                    else
                        output:println("550 Failed to change directory.")
                    end
                end
            elseif cmd == "TYPE" then
                transferType = arg:upper()
                output:println("200 Type set to " .. transferType .. ".")
            elseif cmd == "PASV" then
                if passiveServer then 
                    pcall(function() passiveServer:close() end) 
                    passiveServer = nil 
                end
                passiveServer = luajava.new(ServerSocket, 0)
                passivePort = passiveServer:getLocalPort()
                passiveServer:setSoTimeout(30000)

                local p1 = math.floor(passivePort / 256)
                local p2 = passivePort % 256
                output:println(string.format("227 Entering Passive Mode (127,0,0,1,%d,%d).", p1, p2))
            elseif cmd == "LIST" or cmd == "NLST" then
                output:println("150 Here comes the directory listing.")
                local dataConn = nil
                if passiveServer then
                    dataConn = passiveServer:accept()
                    passiveServer:close()
                    passiveServer = nil
                end

                if dataConn then
                    local _, physical = resolvePath(arg ~= "" and arg or ".")
                    local fList = luajava.new(File, physical)
                    local files = fList:listFiles()
                    local listing = ""
                    if files then
                        for i = 0, files.length - 1 do
                            local fileObj = files[i]
                            local isDir = fileObj:isDirectory() and "d" or "-"
                            local size = fileObj:length()
                            local name = fileObj:getName()
                            listing = listing .. string.format("%srwxr-xr-x 1 owner group %d Jan 01 00:00 %s\r\n", isDir, size, name)
                        end
                    end
                    local outStream = dataConn:getOutputStream()
                    outStream:write(java.lang.String(listing):getBytes("UTF-8"))
                    outStream:flush()
                    dataConn:close()
                    output:println("226 Directory send OK.")
                else
                    output:println("425 No data connection.")
                end
            elseif cmd == "RETR" then
                local _, physical = resolvePath(arg)
                local f = luajava.new(File, physical)
                if not f:exists() or f:isDirectory() then
                    output:println("550 File not found.")
                else
                    output:println("150 Opening data connection.")
                    local dataConn = nil
                    if passiveServer then
                        dataConn = passiveServer:accept()
                        passiveServer:close()
                        passiveServer = nil
                    end

                    if dataConn then
                        local fis = luajava.new(FileInputStream, f)
                        local outStream = dataConn:getOutputStream()
                        local buffer = java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 4096)
                        local bytesRead = fis:read(buffer)
                        while bytesRead > 0 do
                            outStream:write(buffer, 0, bytesRead)
                            bytesRead = fis:read(buffer)
                        end
                        outStream:flush()
                        fis:close()
                        dataConn:close()
                        output:println("226 Transfer complete.")
                    else
                        output:println("425 No data connection.")
                    end
                end
            elseif cmd == "STOR" then
                local _, physical = resolvePath(arg)
                output:println("150 Ok to send data.")
                local dataConn = nil
                if passiveServer then
                    dataConn = passiveServer:accept()
                    passiveServer:close()
                    passiveServer = nil
                end

                if dataConn then
                    local fos = luajava.new(FileOutputStream, physical)
                    local inStream = dataConn:getInputStream()
                    local buffer = java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 4096)
                    local bytesRead = inStream:read(buffer)
                    while bytesRead > 0 do
                        fos:write(buffer, 0, bytesRead)
                        bytesRead = inStream:read(buffer)
                    end
                    fos:close()
                    dataConn:close()
                    output:println("226 Transfer complete.")
                else
                    output:println("425 No data connection.")
                end
            elseif cmd == "DELE" then
                local _, physical = resolvePath(arg)
                local f = luajava.new(File, physical)
                if f:exists() and f:delete() then
                    output:println("250 File deleted.")
                else
                    output:println("550 Could not delete file.")
                end
            elseif cmd == "QUIT" then
                output:println("221 Goodbye.")
                break
            else
                output:println("502 Command not implemented.")
            end
        end
    end)
    pcall(function() clientSocket:close() end)
end

-- ============================================================================
-- Server Thread Manager
-- ============================================================================
local function startFtpServer()
    if serverRunning then return end
    serverRunning = true

    serverThread = luajava.new(Thread, luajava.createProxy("java.lang.Runnable", {
        run = function()
            local serverSocket = nil
            local ok, err = pcall(function()
                serverSocket = luajava.new(ServerSocket, FTP_PORT)
            end)
            if not ok or not serverSocket then
                log("FTP Bind Error: " .. tostring(err))
                serverRunning = false
                return
            end
            log("FTP Server started on port " .. FTP_PORT)

            while serverRunning do
                pcall(function()
                    serverSocket:setSoTimeout(1000)
                    local clientSocket = serverSocket:accept()
                    if clientSocket then
                        luajava.new(Thread, luajava.createProxy("java.lang.Runnable", {
                            run = function() handleClient(clientSocket) end
                        })):start()
                    end
                end)
            end
            pcall(function() serverSocket:close() end)
            log("FTP Server stopped.")
        end
    }))
    serverThread:start()
end

local function stopFtpServer()
    serverRunning = false
    if serverThread then
        pcall(function() serverThread:interrupt() end)
        serverThread = nil
    end
end

-- ============================================================================
-- Android UI Dialog Control Panel
-- ============================================================================
local eventQueue = luajava.new(LinkedBlockingQueue)
local ui = {}

ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local scroll = luajava.new(ScrollView, ACTIVITY)
        local root = luajava.new(LinearLayout, ACTIVITY)
        root:setOrientation(1)
        root:setPadding(24, 18, 24, 18)

        local lblTitle = luajava.new(TextView, ACTIVITY)
        lblTitle:setText("AndroLua Java FTP Server\nRoot: " .. rootDir .. "\nPort: " .. FTP_PORT)
        root:addView(lblTitle)

        ui.tvStatus = luajava.new(TextView, ACTIVITY)
        ui.tvStatus:setPadding(8, 14, 8, 14)
        ui.tvStatus:setText("Status: Stopped")
        root:addView(ui.tvStatus, luajava.new(LayoutParams, -1, -2))

        local btnStart = luajava.new(Button, ACTIVITY)
        btnStart:setText("Start FTP Server")
        btnStart:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) eventQueue:offer("START") end
        }))
        root:addView(btnStart, luajava.new(LayoutParams, -1, -2))

        local btnStop = luajava.new(Button, ACTIVITY)
        btnStop:setText("Stop FTP Server")
        btnStop:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) eventQueue:offer("STOP") end
        }))
        root:addView(btnStop, luajava.new(LayoutParams, -1, -2))

        local btnClose = luajava.new(Button, ACTIVITY)
        btnClose:setText("Close")
        btnClose:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) ui.dlg:dismiss() end
        }))
        root:addView(btnClose, luajava.new(LayoutParams, -1, -2))

        scroll:addView(root)

        ui.dlg = luajava.new(AlertDialogBuilder, ACTIVITY)
            :setTitle("AndroLua FTP Control Panel")
            :setView(scroll)
            :create()

        ui.dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
            onDismiss = function(d) eventQueue:offer("CLOSED") end
        }))
        ui.dlg:show()
    end
}))

while true do
    local cmd = tostring(eventQueue:take())
    if cmd == "CLOSED" then
        stopFtpServer()
        break
    elseif cmd == "START" then
        startFtpServer()
        toast("FTP Server Started on port " .. FTP_PORT, true)
    elseif cmd == "STOP" then
        stopFtpServer()
        toast("FTP Server Stopped", true)
    end
end

return "FTP Server closed"