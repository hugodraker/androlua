toast("Testing Lua GUI components...", false)

local idx, choice = choose("Step 1: Choose Test", { "Run All GUI Popups", "Quick Dialog Only" })
log("Chosen: " .. tostring(choice))

if choice == "Run All GUI Popups" then
    local name = prompt("Step 2: Text Input", "Enter your name:", "Hugo")
    local idxs, tags = multi_choose("Step 3: Multi-Select", { "SMB", "FTP", "SQLDroid", "LuaJ" }, { true, false, true, true })
    local picked_date = date_picker()
    local picked_time = time_picker()

    local pd = progress_dialog("Step 4: Progress", "Processing selections...")
    sleep(1200)
    pd.update("Almost done...")
    sleep(1200)
    pd.close()

    html_dialog("Step 5: HTML Summary", string.format(
        "<h3>GUI Verification Passed</h3><p><b>User:</b> %s<br><b>Date/Time:</b> %s %s</p>",
        tostring(name), tostring(picked_date), tostring(picked_time)
    ))
else
    dialog("Lua Dialog Check", "Native Android AlertDialog is working.")
end