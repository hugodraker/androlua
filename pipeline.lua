-- ============================================================================
-- AndroLua Functional Table Pipeline Demo (Map, Filter, Reduce)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open AndroLua to run the Functional Data Pipeline", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local ScrollView          = luajava.bindClass("android.widget.ScrollView")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local TextView            = luajava.bindClass("android.widget.TextView")
local Button              = luajava.bindClass("android.widget.Button")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")

-- ============================================================================
-- 1. Functional Programming Helpers (Map, Filter, Reduce)
-- ============================================================================
local function map(tbl, func)
    local res = {}
    for i, v in ipairs(tbl) do
        res[i] = func(v, i)
    end
    return res
end

local function filter(tbl, pred)
    local res = {}
    for _, v in ipairs(tbl) do
        if pred(v) then
            table.insert(res, v)
        end
    end
    return res
end

local function reduce(tbl, init, func)
    local acc = init
    for _, v in ipairs(tbl) do
        acc = func(acc, v)
    end
    return acc
end

-- ============================================================================
-- 2. Mock Dataset: Inventory Store Items
-- ============================================================================
local inventory = {
    { name = "Mechanical Keyboard", category = "Peripherals", price = 120.00, stock = 15 },
    { name = "Gaming Mouse",        category = "Peripherals", price = 65.50,  stock = 30 },
    { name = "UltraWide Monitor",   category = "Displays",    price = 450.00, stock = 5  },
    { name = "USB-C Hub",           category = "Accessories", price = 35.00,  stock = 50 },
    { name = "Portable SSD 1TB",    category = "Storage",     price = 110.00, stock = 12 },
    { name = "Ergonomic Chair",     category = "Furniture",   price = 300.00, stock = 4  },
    { name = "Desk Lamp LED",       category = "Furniture",   price = 45.00,  stock = 25 }
}

-- ============================================================================
-- 3. Build Complex Data Pipeline Queries
-- ============================================================================
-- Filter items under $100
local budgetItems = filter(inventory, function(item) return item.price < 100 end)

-- Map budget items to display format string
local formattedBudget = map(budgetItems, function(item)
    return string.format("• %s ($%.2f - Stock: %d)", item.name, item.price, item.stock)
end)

-- Calculate total potential inventory asset value using reduce
local totalAssetValue = reduce(inventory, 0, function(acc, item)
    return acc + (item.price * item.stock)
end)

local reportText = string.format(
    "=== INVENTORY ANALYTICS REPORT ===\n\n" ..
    "Total Catalog Items: %d\n" ..
    "Total Warehouse Asset Value: $%.2f\n\n" ..
    "--- Budget Items (< $100) ---\n%s",
    #inventory,
    totalAssetValue,
    table.concat(formattedBudget, "\n")
)

-- ============================================================================
-- 4. UI Display Dialog
-- ============================================================================
local eventQueue = luajava.new(LinkedBlockingQueue)
local ui = {}

ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local scroll = luajava.new(ScrollView, ACTIVITY)
        local root = luajava.new(LinearLayout, ACTIVITY)
        root:setOrientation(1)
        root:setPadding(24, 18, 24, 18)

        local tv = luajava.new(TextView, ACTIVITY)
        tv:setText(reportText)
        tv:setTextSize(16)
        root:addView(tv, luajava.new(LayoutParams, -1, -2))

        local btnClose = luajava.new(Button, ACTIVITY)
        btnClose:setText("Close")
        btnClose:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) ui.dlg:dismiss() end
        }))
        root:addView(btnClose, luajava.new(LayoutParams, -1, -2))

        scroll:addView(root)

        ui.dlg = luajava.new(AlertDialogBuilder, ACTIVITY)
            :setTitle("Lua Functional Pipeline Demo")
            :setView(scroll)
            :create()

        ui.dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
            onDismiss = function(d) eventQueue:offer("CLOSED") end
        }))
        ui.dlg:show()
    end
}))

eventQueue:take()
return "Pipeline demo closed"