-- ============================================================================
-- AndroLua Full-Screen MS Paint Clone (Fixed Bitmap Factory Call)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open Asyncer onscreen before running this script", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local ScrollView          = luajava.bindClass("android.widget.ScrollView")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local TextView            = luajava.bindClass("android.widget.TextView")
local EditText            = luajava.bindClass("android.widget.EditText")
local Button              = luajava.bindClass("android.widget.Button")
local Bitmap              = luajava.bindClass("android.graphics.Bitmap")
local BitmapConfig        = luajava.bindClass("android.graphics.Bitmap$Config")
local CompressFormat      = luajava.bindClass("android.graphics.Bitmap$CompressFormat")
local BitmapDrawable      = luajava.bindClass("android.graphics.drawable.BitmapDrawable")
local Canvas              = luajava.bindClass("android.graphics.Canvas")
local Paint               = luajava.bindClass("android.graphics.Paint")
local Color               = luajava.bindClass("android.graphics.Color")
local WindowManager       = luajava.bindClass("android.view.WindowManager$LayoutParams")
local Dialog              = luajava.bindClass("android.app.Dialog")
local File                = luajava.bindClass("java.io.File")
local FileOutputStream    = luajava.bindClass("java.io.FileOutputStream")
local BitmapFactory       = luajava.bindClass("android.graphics.BitmapFactory")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")

local workDir = sdcard_dir() .. "/androlua_paint"
mkdirs(workDir)

local currentFileName = "drawing.png"
local W, H = 1080, 1700

local cfgArgb8888 = BitmapConfig:valueOf("ARGB_8888")
local fmtPng      = CompressFormat:valueOf("PNG")

-- Use colon syntax for createBitmap matching the verified working sample[cite: 1]
local bmp    = Bitmap:createBitmap(W, H, cfgArgb8888)
local canvas = luajava.new(Canvas, bmp)
canvas:drawColor(Color.WHITE)

local currentTool = "Pencil"
local currentColor = {r = 0, g = 0, b = 0}
local strokeWidth = 8

local eventQueue = luajava.new(LinkedBlockingQueue)
local lastX, lastY = nil, nil
local startX, startY = nil, nil
local ui = {}

local showOpenBrowser

local function applyColor(paint)
    paint:setARGB(255, currentColor.r, currentColor.g, currentColor.b)
end

-- ============================================================================
-- UI Setup & Fullscreen Launch
-- ============================================================================
ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local ok, err = pcall(function()
            local root = luajava.new(LinearLayout, ACTIVITY)
            root:setOrientation(1) -- VERTICAL
            root:setPadding(2, 2, 2, 2)
            root:setBackgroundColor(Color.WHITE)

            -- ================= Toolbar Row =================
            local toolbar = luajava.new(LinearLayout, ACTIVITY)
            toolbar:setOrientation(0) -- HORIZONTAL

            local function addToolBtn(text, onClick)
                local btn = luajava.new(Button, ACTIVITY)
                btn:setText(text)
                btn:setTextSize(11)
                btn:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
                    onClick = onClick
                }))
                toolbar:addView(btn, luajava.new(LayoutParams, 0, -2, 1.0))
                return btn
            end

            -- 1. Tool Selector Menu
            addToolBtn("Tool: Pencil", function(v)
                local tools = { "Pencil", "Eraser", "Line", "Rect", "Circle", "Text" }
                local b = luajava.new(AlertDialogBuilder, ACTIVITY)
                b:setTitle("Select Tool (Current: " .. currentTool .. ")")
                b:setItems(tools, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                    onClick = function(dialog, which)
                        currentTool = tools[which + 1]
                        v:setText("Tool: " .. currentTool)
                        toast("Selected tool: " .. currentTool, true)
                        
                        if currentTool == "Text" then
                            local input = luajava.new(EditText, ACTIVITY)
                            input:setHint("Enter text to stamp")
                            local tb = luajava.new(AlertDialogBuilder, ACTIVITY)
                            tb:setTitle("Add Text to Canvas")
                            tb:setView(input)
                            tb:setPositiveButton("Stamp Center", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                                onClick = function(d2, w2)
                                    local txt = tostring(input:getText())
                                    if txt ~= "" then
                                        local paint = luajava.new(Paint)
                                        paint:setAntiAlias(true)
                                        applyColor(paint)
                                        paint:setTextSize(48.0)
                                        canvas:drawText(txt, W / 4, H / 2, paint)
                                        if ui.surface then ui.surface:invalidate() end
                                        toast("Text stamped!", true)
                                    end
                                end
                            }))
                            tb:show()
                        end
                    end
                }))
                b:show()
            end)

            -- 2. Color Palette Menu
            addToolBtn("Colors", function(v)
                local cNames = { "Black", "Red", "Green", "Blue", "Yellow", "Cyan", "Magenta", "Gray" }
                local cValues = {
                    {r=0, g=0, b=0},
                    {r=255, g=0, b=0},
                    {r=0, g=255, b=0},
                    {r=0, g=0, b=255},
                    {r=255, g=255, b=0},
                    {r=0, g=255, b=255},
                    {r=255, g=0, b=255},
                    {r=128, g=128, b=128}
                }
                local b = luajava.new(AlertDialogBuilder, ACTIVITY)
                b:setTitle("Color Palette")
                b:setItems(cNames, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                    onClick = function(dialog, which)
                        currentColor = cValues[which + 1]
                        toast("Color changed to " .. cNames[which + 1], true)
                    end
                }))
                b:show()
            end)

            -- 3. File Menu (Clear, Open, Save)
            addToolBtn("File", function(v)
                local options = { "Clear Canvas", "Open PNG...", "Save PNG", "Save As..." }
                local b = luajava.new(AlertDialogBuilder, ACTIVITY)
                b:setTitle("File Menu")
                b:setItems(options, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                    onClick = function(dialog, which)
                        if which == 0 then -- Clear
                            canvas:drawColor(Color.WHITE)
                            if ui.surface then ui.surface:invalidate() end
                            toast("Canvas cleared", true)
                        elseif which == 1 then -- Open
                            showOpenBrowser(workDir)
                        elseif which == 2 then -- Save
                            local path = workDir .. "/" .. currentFileName
                            local fos = luajava.new(FileOutputStream, path)
                            bmp:compress(fmtPng, 100, fos)
                            fos:flush()
                            fos:close()
                            toast("Saved: " .. path, true)
                        elseif which == 3 then -- Save As
                            local input = luajava.new(EditText, ACTIVITY)
                            input:setText(currentFileName)
                            local sb = luajava.new(AlertDialogBuilder, ACTIVITY)
                            sb:setTitle("Save PNG As")
                            sb:setView(input)
                            sb:setPositiveButton("Save", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                                onClick = function(d3, w3)
                                    local name = tostring(input:getText())
                                    if name ~= "" then
                                        if not name:match("%.png$") then name = name .. ".png" end
                                        currentFileName = name
                                        local path = workDir .. "/" .. currentFileName
                                        local fos = luajava.new(FileOutputStream, path)
                                        bmp:compress(fmtPng, 100, fos)
                                        fos:flush()
                                        fos:close()
                                        toast("Saved: " .. path, true)
                                    end
                                end
                            }))
                            sb:show()
                        end
                    end
                }))
                b:show()
            end)

            root:addView(toolbar, luajava.new(LayoutParams, -1, -2))

            -- ================= Scrollable Drawing Surface =================
            local scroll = luajava.new(ScrollView, ACTIVITY)
            ui.surface = luajava.new(TextView, ACTIVITY)
            local drawable = luajava.new(BitmapDrawable, ACTIVITY:getResources(), bmp)
            ui.surface:setBackgroundDrawable(drawable)
            ui.surface:setWidth(W)
            ui.surface:setHeight(H)

            ui.surface:setOnTouchListener(luajava.createProxy("android.view.View$OnTouchListener", {
                onTouch = function(v, event)
                    local action = event:getAction()
                    local vw, vh = v:getWidth(), v:getHeight()
                    if vw <= 0 or vh <= 0 then return true end
                    local bx = (event:getX() / vw) * W
                    local by = (event:getY() / vh) * H

                    local paint = luajava.new(Paint)
                    paint:setAntiAlias(true)
                    paint:setStrokeWidth(strokeWidth)

                    if currentTool == "Eraser" then
                        paint:setARGB(255, 255, 255, 255)
                    else
                        applyColor(paint)
                    end

                    if action == 0 then -- ACTION_DOWN
                        lastX, lastY = bx, by
                        startX, startY = bx, by
                    elseif action == 2 then -- ACTION_MOVE
                        if currentTool == "Pencil" and lastX ~= nil then
                            paint:setStrokeWidth(strokeWidth)
                            canvas:drawLine(lastX, lastY, bx, by, paint)
                            lastX, lastY = bx, by
                            v:invalidate()
                        elseif currentTool == "Eraser" and lastX ~= nil then
                            paint:setStrokeWidth(strokeWidth * 4)
                            canvas:drawLine(lastX, lastY, bx, by, paint)
                            lastX, lastY = bx, by
                            v:invalidate()
                        end
                    elseif action == 1 then -- ACTION_UP
                        if currentTool == "Line" and startX ~= nil then
                            canvas:drawLine(startX, startY, bx, by, paint)
                        elseif currentTool == "Rect" and startX ~= nil then
                            local left = math.min(startX, bx)
                            local top = math.min(startY, by)
                            local right = math.max(startX, bx)
                            local bottom = math.max(startY, by)
                            canvas:drawRect(left, top, right, bottom, paint)
                        elseif currentTool == "Circle" and startX ~= nil then
                            local radius = math.sqrt((bx - startX)^2 + (by - startY)^2)
                            canvas:drawCircle(startX, startY, radius, paint)
                        end
                        lastX, lastY = nil, nil
                        startX, startY = nil, nil
                        v:invalidate()
                    end
                    return true
                end
            }))

            scroll:addView(ui.surface, luajava.new(LayoutParams, W, H))
            root:addView(scroll, luajava.new(LayoutParams, -1, 0, 1.0))

            local dlg = luajava.new(Dialog, ACTIVITY)
            dlg:requestWindowFeature(1) -- FEATURE_NO_TITLE
            dlg:setContentView(root)

            dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
                onDismiss = function(d)
                    eventQueue:offer("CLOSED")
                end
            }))

            _G.__activePaintDlg = dlg
            dlg:show()
            dlg:getWindow():setLayout(WindowManager.MATCH_PARENT, WindowManager.MATCH_PARENT)
        end)

        if not ok then
            toast("Paint UI error: " .. tostring(err), true)
            eventQueue:offer("CLOSED")
        end
    end
}))

-- ============================================================================
-- PNG Folder Browser Implementation
-- ============================================================================
showOpenBrowser = function(targetDir)
    local dirFile = luajava.new(File, targetDir)
    if not dirFile:exists() or not dirFile:isDirectory() then
        workDir = sdcard_dir() or "/sdcard"
        dirFile = luajava.new(File, workDir)
    end

    local filesList = dirFile:listFiles()
    local displayNames = {}
    local resolvedPaths = {}

    local parentFile = dirFile:getParentFile()
    if parentFile ~= nil then
        table.insert(displayNames, "[..] (Parent Directory)")
        table.insert(resolvedPaths, parentFile:getAbsolutePath())
    end

    if filesList then
        for i = 0, filesList.length - 1 do
            local f = filesList[i]
            if f and f:exists() then
                if f:isDirectory() then
                    table.insert(displayNames, "[DIR] " .. f:getName())
                    table.insert(resolvedPaths, f:getAbsolutePath())
                elseif f:getName():match("%.png$") then
                    table.insert(displayNames, f:getName())
                    table.insert(resolvedPaths, f:getAbsolutePath())
                end
            end
        end
    end

    ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
        run = function()
            local b = luajava.new(AlertDialogBuilder, ACTIVITY)
            b:setTitle("Open PNG File")
            b:setItems(displayNames, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    local targetPath = resolvedPaths[which + 1]
                    local targetFile = luajava.new(File, targetPath)
                    
                    if targetFile:isDirectory() then
                        showOpenBrowser(targetPath)
                    else
                        local loadedBmp = BitmapFactory:decodeFile(targetPath)
                        if loadedBmp and canvas then
                            canvas:drawColor(Color.WHITE)
                            canvas:drawBitmap(loadedBmp, 0, 0, nil)
                            if ui.surface then ui.surface:invalidate() end
                            currentFileName = targetFile:getName()
                            toast("Opened: " .. currentFileName, true)
                        end
                    end
                end
            }))
            b:setNegativeButton("Cancel", nil)
            b:show()
        end
    }))
end

eventQueue:take()
return "MS Paint closed"