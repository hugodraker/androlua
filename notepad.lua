-- ============================================================================
-- AndroLua Full-Screen Notepad (Robust File I/O & Full Window Height)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open AndroLua to run the Notepad", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local EditText            = luajava.bindClass("android.widget.EditText")
local Button              = luajava.bindClass("android.widget.Button")
local ScrollView          = luajava.bindClass("android.widget.ScrollView")
local WindowManager       = luajava.bindClass("android.view.WindowManager$LayoutParams")
local File                = luajava.bindClass("java.io.File")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")

local currentDir = sdcard_dir() or "/sdcard"
local currentFileName = "untitled.txt"
local wordWrapEnabled = true

local eventQueue = luajava.new(LinkedBlockingQueue)
local ui = {}

-- ============================================================================
-- Robust File I/O using Native Lua IO
-- ============================================================================
local function saveFile(dirPath, filename, content)
    local path = dirPath .. "/" .. filename
    local f, err = io.open(path, "w")
    if not f then return false, err end
    f:write(content)
    f:close()
    return true, path
end

local function loadFile(filePath)
    local f, err = io.open(filePath, "r")
    if not f then return nil end
    local content = f:read("*all")
    f:close()
    return content
end

local showOpenBrowser

-- ============================================================================
-- UI Setup & Fullscreen Layout
-- ============================================================================
ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local root = luajava.new(LinearLayout, ACTIVITY)
        root:setOrientation(1) -- VERTICAL
        root:setPadding(4, 4, 4, 4)

        -- ================= Toolbar Row =================
        local toolbar = luajava.new(LinearLayout, ACTIVITY)
        toolbar:setOrientation(0) -- HORIZONTAL

        local function addToolBtn(text, onClick)
            local btn = luajava.new(Button, ACTIVITY)
            btn:setText(text)
            btn:setTextSize(12)
            btn:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
                onClick = onClick
            }))
            toolbar:addView(btn, luajava.new(LayoutParams, 0, -2, 1.0))
            return btn
        end

        -- ================= Editor & Full-Height ScrollView =================
        ui.editText = luajava.new(EditText, ACTIVITY)
        ui.editText:setGravity(3) -- Gravity.TOP | Gravity.START
        ui.editText:setHint("Start typing your note here...")
        ui.editText:setTextSize(16)
        
        ui.scrollContainer = luajava.new(ScrollView, ACTIVITY)
        ui.scrollContainer:setFillViewport(true)
        ui.scrollContainer:addView(ui.editText, luajava.new(LayoutParams, -1, -1))
        
        -- ================= Menu Handlers =================
        -- File Menu
        addToolBtn("File", function(v)
            local options = { "New", "Open...", "Save", "Save As..." }
            local builder = luajava.new(AlertDialogBuilder, ACTIVITY)
            builder:setTitle("File Menu (" .. currentFileName .. ")")
            builder:setItems(options, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    if which == 0 then -- New
                        ui.editText:setText("")
                        currentFileName = "untitled.txt"
                        toast("New document created", true)
                    elseif which == 1 then -- Open...
                        showOpenBrowser(currentDir)
                    elseif which == 2 then -- Save
                        local text = tostring(ui.editText:getText())
                        local ok, path = saveFile(currentDir, currentFileName, text)
                        if ok then toast("Saved to " .. path, true) else toast("Save failed", true) end
                    elseif which == 3 then -- Save As
                        local input = luajava.new(EditText, ACTIVITY)
                        input:setText(currentFileName)
                        local b3 = luajava.new(AlertDialogBuilder, ACTIVITY)
                        b3:setTitle("Save As in: " .. currentDir)
                        b3:setView(input)
                        b3:setPositiveButton("Save", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                            onClick = function(d3, w3)
                                local name = tostring(input:getText())
                                if name ~= "" then
                                    currentFileName = name
                                    local text = tostring(ui.editText:getText())
                                    saveFile(currentDir, currentFileName, text)
                                    toast("Saved as " .. name, true)
                                end
                            end
                        }))
                        b3:setNegativeButton("Cancel", nil)
                        b3:show()
                    end
                end
            }))
            builder:show()
        end)

        -- Edit Menu
        addToolBtn("Edit", function(v)
            local options = { "Cut", "Copy", "Paste", "Select All" }
            local builder = luajava.new(AlertDialogBuilder, ACTIVITY)
            builder:setTitle("Edit Menu")
            builder:setItems(options, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    if which == 0 then ui.editText:onTextContextMenuItem(16908321)
                    elseif which == 1 then ui.editText:onTextContextMenuItem(16908322)
                    elseif which == 2 then ui.editText:onTextContextMenuItem(16908337)
                    elseif which == 3 then ui.editText:selectAll()
                    end
                end
            }))
            builder:show()
        end)

        -- Search / Replace Menu
        addToolBtn("Search", function(v)
            local options = { "Find", "Replace", "Go To Line" }
            local builder = luajava.new(AlertDialogBuilder, ACTIVITY)
            builder:setTitle("Search & Navigation")
            builder:setItems(options, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    if which == 0 then
                        local input = luajava.new(EditText, ACTIVITY)
                        input:setHint("Enter text to find")
                        local b2 = luajava.new(AlertDialogBuilder, ACTIVITY)
                        b2:setTitle("Find")
                        b2:setView(input)
                        b2:setPositiveButton("Find", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                            onClick = function(d2, w2)
                                local query = tostring(input:getText())
                                local content = tostring(ui.editText:getText())
                                local startIdx, endIdx = content:find(query, 1, true)
                                if startIdx then
                                    ui.editText:setSelection(startIdx - 1, endIdx)
                                    toast("Found at position " .. startIdx, true)
                                else
                                    toast("Text not found", true)
                                end
                            end
                        }))
                        b2:show()
                    elseif which == 1 then
                        local layout = luajava.new(LinearLayout, ACTIVITY)
                        layout:setOrientation(1)
                        local findBox = luajava.new(EditText, ACTIVITY)
                        findBox:setHint("Find what")
                        local repBox = luajava.new(EditText, ACTIVITY)
                        repBox:setHint("Replace with")
                        layout:addView(findBox)
                        layout:addView(repBox)

                        local b3 = luajava.new(AlertDialogBuilder, ACTIVITY)
                        b3:setTitle("Replace All")
                        b3:setView(layout)
                        b3:setPositiveButton("Replace", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                            onClick = function(d3, w3)
                                local fStr = tostring(findBox:getText())
                                local rStr = tostring(repBox:getText())
                                local content = tostring(ui.editText:getText())
                                local newContent, count = content:gsub(fStr, rStr)
                                ui.editText:setText(newContent)
                                toast("Replaced " .. count .. " occurrences", true)
                            end
                        }))
                        b3:show()
                    elseif which == 2 then
                        local input = luajava.new(EditText, ACTIVITY)
                        input:setHint("Line number")
                        local b4 = luajava.new(AlertDialogBuilder, ACTIVITY)
                        b4:setTitle("Go To Line")
                        b4:setView(input)
                        b4:setPositiveButton("Go", luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                            onClick = function(d4, w4)
                                local lineNum = tonumber(tostring(input:getText()))
                                if lineNum then
                                    local content = tostring(ui.editText:getText())
                                    local currentLine = 1
                                    local targetPos = 0
                                    for line in (content .. "\n"):gmatch("(.-)\n") do
                                        if currentLine == lineNum then break end
                                        targetPos = targetPos + #line + 1
                                        currentLine = currentLine + 1
                                    end
                                    ui.editText:setSelection(math.min(targetPos, #content))
                                    toast("Moved to line " .. lineNum, true)
                                end
                            end
                        }))
                        b4:show()
                    end
                end
            }))
            builder:show()
        end)

        -- Format Menu (Word Wrap Toggle)
        addToolBtn("Format", function(v)
            local wrapLabel = wordWrapEnabled and "Disable Word Wrap" or "Enable Word Wrap"
            local options = { wrapLabel }
            local builder = luajava.new(AlertDialogBuilder, ACTIVITY)
            builder:setTitle("Format Menu")
            builder:setItems(options, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    wordWrapEnabled = not wordWrapEnabled
                    ui.editText:setHorizontallyScrolling(not wordWrapEnabled)
                    toast("Word Wrap: " .. tostring(wordWrapEnabled), true)
                end
            }))
            builder:show()
        end)

        root:addView(toolbar, luajava.new(LayoutParams, -1, -2))
        root:addView(ui.scrollContainer, luajava.new(LayoutParams, -1, 0, 1.0))

        ui.dlg = luajava.new(AlertDialogBuilder, ACTIVITY)
            :setTitle("AndroLua Notepad")
            :setView(root)
            :create()

        ui.dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
            onDismiss = function(d) eventQueue:offer("CLOSED") end
        }))
        
        ui.dlg:show()
        ui.dlg:getWindow():setLayout(WindowManager.MATCH_PARENT, WindowManager.MATCH_PARENT)
    end
}))

-- ============================================================================
-- Folder Browser implementation
-- ============================================================================
showOpenBrowser = function(targetDir)
    local dirFile = luajava.new(File, targetDir)
    if not dirFile:exists() or not dirFile:isDirectory() then
        currentDir = sdcard_dir() or "/sdcard"
        dirFile = luajava.new(File, currentDir)
    end

    currentDir = dirFile:getAbsolutePath()
    local filesList = dirFile:listFiles()
    
    local displayNames = {}
    local resolvedPaths = {}

    local parentFile = dirFile:getParentFile()
    if parentFile ~= nil then
        table.insert(displayNames, "[..] (Parent Directory)")
        table.insert(resolvedPaths, parentFile:getAbsolutePath())
    end

    if filesList then
        local folders = {}
        local regularFiles = {}
        
        for i = 0, filesList.length - 1 do
            local f = filesList[i]
            if f and f:exists() then
                if f:isDirectory() then
                    table.insert(folders, f)
                else
                    table.insert(regularFiles, f)
                end
            end
        end

        for _, f in ipairs(folders) do
            table.insert(displayNames, "[DIR] " .. f:getName())
            table.insert(resolvedPaths, f:getAbsolutePath())
        end
        for _, f in ipairs(regularFiles) do
            table.insert(displayNames, f:getName())
            table.insert(resolvedPaths, f:getAbsolutePath())
        end
    end

    ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
        run = function()
            local b = luajava.new(AlertDialogBuilder, ACTIVITY)
            b:setTitle("Open: " .. currentDir)
            b:setItems(displayNames, luajava.createProxy("android.content.DialogInterface$OnClickListener", {
                onClick = function(dialog, which)
                    local targetPath = resolvedPaths[which + 1]
                    local targetFile = luajava.new(File, targetPath)
                    
                    if targetFile:isDirectory() then
                        showOpenBrowser(targetPath)
                    else
                        local text = loadFile(targetPath)
                        if text then
                            ui.editText:setText(text)
                            currentFileName = targetFile:getName()
                            currentDir = targetFile:getParent()
                            toast("Opened: " .. currentFileName, true)
                        else
                            toast("Failed to read file", true)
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
return "Notepad closed"