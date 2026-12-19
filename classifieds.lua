-- ============================================================================
-- AndroLua Classifieds HTTP Server (Craigslist-Style Marketplace)
-- Features: Hardcoded Users, Session Login, Create/Delete Ads with Photos,
--           In-App Buyer/Seller Replies (Zero Email), SQLite + File Storage
-- ============================================================================

local ServerSocket  = luajava.bindClass("java.net.ServerSocket")
local DataInputStream = luajava.bindClass("java.io.DataInputStream")
local ByteArrayClass= luajava.bindClass("java.lang.Byte")
local ArrayClass    = luajava.bindClass("java.lang.reflect.Array")
local URLDecoder    = luajava.bindClass("java.net.URLDecoder")
local SecureRandom  = luajava.bindClass("java.security.SecureRandom")

-- ============================================================================
-- Configuration & Hardcoded User Accounts
-- ============================================================================
local PORT = 8091

local USERS = {
    admin = "admin123",
    hugo  = "123",
    guest = "guest123"
}

local BASE_DIR   = sdcard_dir() .. "/androlua/classifieds"
local UPLOAD_DIR = BASE_DIR .. "/uploads"
local DB_PATH    = BASE_DIR .. "/classifieds.db"

mkdirs(BASE_DIR)
mkdirs(UPLOAD_DIR)

-- Initialize SQLite tables via built-in sql_query
local _, initErr = sql_query(DB_PATH, [[
    CREATE TABLE IF NOT EXISTS ads (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        seller TEXT NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        price TEXT NOT NULL,
        description TEXT NOT NULL,
        image_file TEXT DEFAULT '',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS replies (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ad_id INTEGER NOT NULL,
        sender TEXT NOT NULL,
        recipient TEXT NOT NULL,
        message TEXT NOT NULL,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
]])

if initErr then
    log("SQLite init error: " .. tostring(initErr))
    return "DB Error: " .. tostring(initErr)
end

-- Active login sessions: sessions[token] = username
local sessions = {}
local rng = luajava.new(SecureRandom)

local function newSessionToken()
    local bytes = ArrayClass:newInstance(ByteArrayClass.TYPE, 16)
    rng:nextBytes(bytes)
    local hex = {}
    for i = 0, 15 do
        local b = ArrayClass:getByte(bytes, i)
        if b < 0 then b = b + 256 end
        hex[i + 1] = string.format("%02x", b)
    end
    return table.concat(hex)
end

-- ============================================================================
-- HTML, URL, Form & SQL Helpers
-- ============================================================================
local function escHtml(s)
    if s == nil then return "" end
    s = tostring(s)
    s = string.gsub(s, "&", "&amp;")
    s = string.gsub(s, "<", "&lt;")
    s = string.gsub(s, ">", "&gt;")
    s = string.gsub(s, '"', "&quot;")
    s = string.gsub(s, "'", "&#39;")
    return s
end

local function escSql(s)
    if s == nil then return "" end
    return string.gsub(tostring(s), "'", "''")
end

local function urlDecode(s)
    if s == nil then return "" end
    local ok, res = pcall(function()
        return tostring(URLDecoder:decode(s, "UTF-8"))
    end)
    return ok and res or s
end

local function parseFormUrlEncoded(body)
    local params = {}
    if not body or #body == 0 then return params end
    for pair in string.gmatch(body, "([^&]+)") do
        local eq = string.find(pair, "=", 1, true)
        if eq then
            local k = urlDecode(string.sub(pair, 1, eq - 1))
            local v = urlDecode(string.sub(pair, eq + 1))
            params[k] = v
        else
            params[urlDecode(pair)] = ""
        end
    end
    return params
end

local function parseCookies(cookieHeader)
    local cookies = {}
    if not cookieHeader then return cookies end
    for k, v in string.gmatch(cookieHeader, "([%w_%-]+)=([^;%s]+)") do
        cookies[k] = v
    end
    return cookies
end

-- ============================================================================
-- Socket Request Reader & HTTP Response Writer
-- ============================================================================
local function readLine(inStream)
    local chars = {}
    while true do
        local b = inStream:read()
        if b == -1 then
            if #chars == 0 then return nil end
            break
        end
        if b == 10 then -- '\n'
            break
        elseif b ~= 13 then -- ignore '\r'
            chars[#chars + 1] = string.char(b)
        end
    end
    return table.concat(chars)
end

local function readExactBytes(dis, count)
    if count <= 0 then return "" end
    local buf = ArrayClass:newInstance(ByteArrayClass.TYPE, count)
    dis:readFully(buf)
    local out = {}
    local part = {}
    local pIdx = 1
    for i = 0, count - 1 do
        local b = ArrayClass:getByte(buf, i)
        if b < 0 then b = b + 256 end
        part[pIdx] = string.char(b)
        pIdx = pIdx + 1
        if pIdx > 4096 then
            out[#out + 1] = table.concat(part)
            part = {}
            pIdx = 1
        end
    end
    if pIdx > 1 then out[#out + 1] = table.concat(part) end
    return table.concat(out)
end

local function sendHttp(outStream, statusCode, statusText, contentType, bodyBytes, extraHeaders)
    local hdr = {
        "HTTP/1.1 " .. tostring(statusCode) .. " " .. statusText,
        "Content-Type: " .. contentType,
        "Content-Length: " .. tostring(#bodyBytes),
        "Connection: close"
    }
    if extraHeaders then
        for i = 1, #extraHeaders do
            hdr[#hdr + 1] = extraHeaders[i]
        end
    end
    local raw = table.concat(hdr, "\r\n") .. "\r\n\r\n" .. bodyBytes
    local javaStr = luajava.new(JavaString, raw, "ISO-8859-1")
    outStream:write(javaStr:getBytes("ISO-8859-1"))
    outStream:flush()
end

local function sendRedirect(outStream, location, extraHeaders)
    local hdrs = { "Location: " .. location }
    if extraHeaders then
        for i = 1, #extraHeaders do hdrs[#hdrs + 1] = extraHeaders[i] end
    end
    sendHttp(outStream, 302, "Found", "text/plain; charset=UTF-8", "Redirecting...", hdrs)
end

-- ============================================================================
-- HTML Page Templates
-- ============================================================================
local CSS = [[
<style>
body{font-family:sans-serif;max-width:860px;margin:0 auto;padding:12px;background:#f6f6f2;color:#222}
header{background:#3b5998;color:#fff;padding:12px 16px;border-radius:4px;display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap}
header a{color:#fff;text-decoration:none;margin-left:12px;font-weight:bold}
.card{background:#fff;border:1px solid #ccc;padding:14px;margin:12px 0;border-radius:4px}
.ad-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:12px;margin-top:12px}
.ad-item{background:#fff;border:1px solid #ccc;padding:10px;border-radius:4px}
.ad-item img{width:100%;height:170px;object-fit:cover;border:1px solid #ddd;background:#eee}
.price{color:#1b7e3c;font-weight:bold;font-size:1.1em}
.cat{background:#e8eef5;padding:2px 6px;border-radius:3px;font-size:0.85em}
input,select,textarea,button{width:100%;padding:8px;margin:6px 0;box-sizing:border-box;font-size:14px}
button{background:#3b5998;color:#fff;border:none;border-radius:3px;cursor:pointer;font-weight:bold}
button.danger{background:#c62828}
.reply-box{background:#f0f4f8;border-left:3px solid #3b5998;padding:8px 12px;margin:8px 0}
.bar{display:flex;gap:8px;margin:10px 0;flex-wrap:wrap}
.bar a{background:#e2e6ea;color:#222;padding:6px 10px;text-decoration:none;border-radius:3px;font-size:13px}
</style>
]]

local function wrapLayout(title, user, contentHtml)
    local nav = user
        and string.format('<span>Logged in as <b>%s</b> <a href="/">Listings</a> <a href="/new">+ Post Ad</a> <a href="/inbox">My Replies</a> <a href="/logout">Logout</a></span>', escHtml(user))
        or '<span><a href="/login">Sign In</a></span>'
    return '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        .. '<title>' .. escHtml(title) .. '</title>' .. CSS .. '</head><body>'
        .. '<header><div><b>AndroLua Classifieds</b></div>' .. nav .. '</header>'
        .. contentHtml .. '</body></html>'
end

local function renderLoginPage(errMsg)
    local err = errMsg and ('<p style="color:#c62828"><b>' .. escHtml(errMsg) .. '</b></p>') or ''
    local body = '<div class="card" style="max-width:420px;margin:30px auto">'
        .. '<h2>Sign In to Classifieds</h2>' .. err
        .. '<form method="POST" action="/login">'
        .. '<label>Username</label><input name="username" required autofocus>'
        .. '<label>Password</label><input name="password" type="password" required>'
        .. '<button type="submit">Log In</button>'
        .. '</form>'
        .. '<p style="font-size:12px;color:#666">Demo accounts: <b>admin</b> / admin123, <b>hugo</b> / hugo123, <b>guest</b> / guest123</p>'
        .. '</div>'
    return wrapLayout("Login - AndroLua Classifieds", nil, body)
end

local function renderHomePage(user, catFilter, searchQuery)
    local where = {}
    if catFilter and #catFilter > 0 and catFilter ~= "All" then
        where[#where + 1] = "category = '" .. escSql(catFilter) .. "'"
    end
    if searchQuery and #searchQuery > 0 then
        local q = escSql(searchQuery)
        where[#where + 1] = "(title LIKE '%" .. q .. "%' OR description LIKE '%" .. q .. "%')"
    end
    local sql = "SELECT id, seller, category, title, price, image_file, created_at FROM ads"
    if #where > 0 then
        sql = sql .. " WHERE " .. table.concat(where, " AND ")
    end
    sql = sql .. " ORDER BY id DESC;"

    local rows = sql_query(DB_PATH, sql) or {}

    local filterBar = '<div class="bar">'
        .. '<a href="/">All</a>'
        .. '<a href="/?cat=Electronics">Electronics</a>'
        .. '<a href="/?cat=Vehicles">Vehicles</a>'
        .. '<a href="/?cat=Tools">Tools</a>'
        .. '<a href="/?cat=Furniture">Furniture</a>'
        .. '<a href="/?cat=Free">Free</a>'
        .. '</div>'
        .. '<form method="GET" action="/" style="display:flex;gap:6px">'
        .. '<input name="q" placeholder="Search listings..." value="' .. escHtml(searchQuery or "") .. '">'
        .. '<button type="submit" style="width:120px">Search</button>'
        .. '</form>'

    local cards = {}
    if #rows == 0 then
        cards[#cards + 1] = '<div class="card">No listings found. <a href="/new">Post the first ad!</a></div>'
    else
        cards[#cards + 1] = '<div class="ad-grid">'
        for i = 1, #rows do
            local r = rows[i]
            local imgTag = (r.image_file and #r.image_file > 0)
                and ('<img src="/img/' .. escHtml(r.image_file) .. '" alt="photo">')
                or '<div style="height:170px;background:#eee;display:flex;align-items:center;justify-content:center;color:#888">No Photo</div>'
            cards[#cards + 1] = string.format(
                '<div class="ad-item"><a href="/ad?id=%s">%s</a>'
                .. '<div style="margin-top:6px"><span class="cat">%s</span> <span class="price">$%s</span></div>'
                .. '<h3 style="margin:6px 0"><a href="/ad?id=%s" style="color:#1a0dab;text-decoration:none">%s</a></h3>'
                .. '<small>Seller: <b>%s</b> &bull; %s</small></div>',
                escHtml(r.id), imgTag, escHtml(r.category), escHtml(r.price),
                escHtml(r.id), escHtml(r.title), escHtml(r.seller), escHtml(r.created_at)
            )
        end
        cards[#cards + 1] = '</div>'
    end

    return wrapLayout("Listings - AndroLua Classifieds", user, filterBar .. table.concat(cards))
end

local function renderNewAdPage(user)
    -- Client-side FileReader converts chosen picture to Base64 in a hidden field so standard urlencoded POST handles binary images reliably
    local body = [[
    <div class="card">
        <h2>Post a New Classified Ad</h2>
        <form method="POST" action="/new" id="adForm">
            <label>Category</label>
            <select name="category">
                <option>Electronics</option>
                <option>Vehicles</option>
                <option>Tools</option>
                <option>Furniture</option>
                <option>Free</option>
            </select>
            <label>Title</label>
            <input name="title" required placeholder="e.g. ThinkPad Laptop or Oscilloscope">
            <label>Price ($)</label>
            <input name="price" required placeholder="50">
            <label>Description</label>
            <textarea name="description" rows="4" required placeholder="Condition, location, details..."></textarea>
            <label>Attach Picture (optional)</label>
            <input type="file" id="picFile" accept="image/*">
            <input type="hidden" name="img_b64" id="img_b64">
            <input type="hidden" name="img_ext" id="img_ext">
            <div id="preview" style="margin:8px 0"></div>
            <button type="submit" id="submitBtn">Publish Listing</button>
        </form>
    </div>
    <script>
    document.getElementById('picFile').addEventListener('change', function(e) {
        var file = e.target.files[0];
        if (!file) return;
        var ext = (file.name.split('.').pop() || 'jpg').toLowerCase();
        document.getElementById('img_ext').value = ext;
        var reader = new FileReader();
        reader.onload = function(ev) {
            var dataUrl = ev.target.result;
            var comma = dataUrl.indexOf(',');
            document.getElementById('img_b64').value = comma >= 0 ? dataUrl.substring(comma + 1) : dataUrl;
            document.getElementById('preview').innerHTML = '<img src="' + dataUrl + '" style="max-width:240px;max-height:180px;border:1px solid #ccc">';
        };
        reader.readAsDataURL(file);
    });
    </script>
    ]]
    return wrapLayout("Post Ad - AndroLua Classifieds", user, body)
end

local function renderAdDetailPage(user, adId)
    local rows = sql_query(DB_PATH, "SELECT * FROM ads WHERE id = " .. tostring(tonumber(adId) or 0) .. ";") or {}
    if #rows == 0 then
        return wrapLayout("Not Found", user, '<div class="card">Listing not found. <a href="/">Back</a></div>')
    end
    local ad = rows[1]

    local imgHtml = (ad.image_file and #ad.image_file > 0)
        and ('<p><img src="/img/' .. escHtml(ad.image_file) .. '" style="max-width:100%;max-height:420px;border:1px solid #ccc"></p>')
        or ''

    local deleteBtn = ""
    if user == ad.seller or user == "admin" then
        deleteBtn = string.format(
            '<form method="POST" action="/delete" onsubmit="return confirm(\'Delete this ad?\')">'
            .. '<input type="hidden" name="id" value="%s">'
            .. '<button type="submit" class="danger" style="width:auto;padding:8px 16px">Delete This Ad</button></form>',
            escHtml(ad.id)
        )
    end

    -- Load all in-app replies for this ad
    local repRows = sql_query(DB_PATH,
        "SELECT sender, recipient, message, created_at FROM replies WHERE ad_id = "
        .. tostring(tonumber(ad.id) or 0) .. " ORDER BY id ASC;"
    ) or {}

    local repliesHtml = { '<h3>In-App Messages / Replies (' .. #repRows .. ')</h3>' }
    if #repRows == 0 then
        repliesHtml[#repliesHtml + 1] = '<p style="color:#666">No replies yet. Send a message below.</p>'
    else
        for i = 1, #repRows do
            local rp = repRows[i]
            repliesHtml[#repliesHtml + 1] = string.format(
                '<div class="reply-box"><b>%s</b> &rarr; <b>%s</b> <small>(%s)</small><p style="margin:4px 0 0 0">%s</p></div>',
                escHtml(rp.sender), escHtml(rp.recipient), escHtml(rp.created_at), escHtml(rp.message)
            )
        end
    end

    local replyForm = string.format([[
        <form method="POST" action="/reply">
            <input type="hidden" name="ad_id" value="%s">
            <label>Send In-App Reply to <b>%s</b> (no email used):</label>
            <textarea name="message" rows="3" required placeholder="Write your message or offer..."></textarea>
            <button type="submit">Send Reply</button>
        </form>
    ]], escHtml(ad.id), escHtml(ad.seller))

    local body = string.format(
        '<div class="card"><span class="cat">%s</span> <span class="price" style="margin-left:8px">$%s</span>'
        .. '<h2>%s</h2><p>Posted by <b>%s</b> on %s</p>%s<p style="white-space:pre-wrap">%s</p>%s</div>'
        .. '<div class="card">%s%s</div>',
        escHtml(ad.category), escHtml(ad.price), escHtml(ad.title),
        escHtml(ad.seller), escHtml(ad.created_at), imgHtml, escHtml(ad.description),
        deleteBtn, table.concat(repliesHtml), replyForm
    )
    return wrapLayout(ad.title, user, body)
end

local function renderInboxPage(user)
    local u = escSql(user)
    local rows = sql_query(DB_PATH, string.format([[
        SELECT r.id, r.ad_id, r.sender, r.recipient, r.message, r.created_at, a.title AS ad_title
        FROM replies r
        LEFT JOIN ads a ON a.id = r.ad_id
        WHERE r.recipient = '%s' OR r.sender = '%s'
        ORDER BY r.id DESC;
    ]], u, u)) or {}

    local items = { '<div class="card"><h2>My In-App Replies (' .. #rows .. ')</h2>' }
    if #rows == 0 then
        items[#items + 1] = '<p>No messages yet.</p>'
    else
        for i = 1, #rows do
            local r = rows[i]
            items[#items + 1] = string.format(
                '<div class="reply-box">Ad: <a href="/ad?id=%s"><b>%s</b></a> &bull; '
                .. '<b>%s</b> &rarr; <b>%s</b> <small>(%s)</small>'
                .. '<p style="margin:4px 0 0 0">%s</p></div>',
                escHtml(r.ad_id), escHtml(r.ad_title or ("Ad #" .. tostring(r.ad_id))),
                escHtml(r.sender), escHtml(r.recipient), escHtml(r.created_at), escHtml(r.message)
            )
        end
    end
    items[#items + 1] = '</div>'
    return wrapLayout("My Replies - AndroLua Classifieds", user, table.concat(items))
end

-- ============================================================================
-- HTTP Request Router
-- ============================================================================
local function handleClient(clientSock)
    local ok, err = pcall(function()
        clientSock:setSoTimeout(15000)
        local inStream = clientSock:getInputStream()
        local dis = luajava.new(DataInputStream, inStream)
        local outStream = clientSock:getOutputStream()

        local reqLine = readLine(inStream)
        if not reqLine or #reqLine == 0 then return end

        local method, target = string.match(reqLine, "^(%S+)%s+(%S+)")
        if not method then return end

        local path = target
        local queryStr = ""
        local qPos = string.find(target, "?", 1, true)
        if qPos then
            path = string.sub(target, 1, qPos - 1)
            queryStr = string.sub(target, qPos + 1)
        end

        local headers = {}
        local contentLen = 0
        while true do
            local hLine = readLine(inStream)
            if not hLine or #hLine == 0 then break end
            local colon = string.find(hLine, ":", 1, true)
            if colon then
                local hk = string.lower(string.sub(hLine, 1, colon - 1):match("^%s*(.-)%s*$"))
                local hv = string.sub(hLine, colon + 1):match("^%s*(.-)%s*$")
                headers[hk] = hv
                if hk == "content-length" then
                    contentLen = tonumber(hv) or 0
                end
            end
        end

        local body = ""
        if contentLen > 0 and contentLen <= 12 * 1024 * 1024 then
            body = readExactBytes(dis, contentLen)
        end

        local cookies = parseCookies(headers["cookie"])
        local token = cookies["sid"]
        local user = token and sessions[token] or nil

        -- Public routes: /login and uploaded images /img/<filename>
        if path == "/login" then
            if method == "POST" then
                local form = parseFormUrlEncoded(body)
                local u = form["username"] or ""
                local p = form["password"] or ""
                if USERS[u] ~= nil and USERS[u] == p then
                    local sid = newSessionToken()
                    sessions[sid] = u
                    sendRedirect(outStream, "/", { "Set-Cookie: sid=" .. sid .. "; Path=/; HttpOnly" })
                else
                    sendHttp(outStream, 401, "Unauthorized", "text/html; charset=UTF-8", renderLoginPage("Invalid username or password."))
                end
            else
                sendHttp(outStream, 200, "OK", "text/html; charset=UTF-8", renderLoginPage(nil))
            end
            return
        end

        if string.sub(path, 1, 5) == "/img/" then
            local fname = string.match(string.sub(path, 6), "^([%w_%-]+%.[%w]+)$")
            if fname then
                local imgBytes = read_binary(UPLOAD_DIR .. "/" .. fname)
                if imgBytes then
                    local mime = "image/jpeg"
                    if string.match(fname, "%.png$") then mime = "image/png"
                    elseif string.match(fname, "%.gif$") then mime = "image/gif"
                    elseif string.match(fname, "%.webp$") then mime = "image/webp" end
                    sendHttp(outStream, 200, "OK", mime, imgBytes)
                    return
                end
            end
            sendHttp(outStream, 404, "Not Found", "text/plain", "Image not found")
            return
        end

        -- Require login for all marketplace actions
        if not user then
            sendRedirect(outStream, "/login")
            return
        end

        if path == "/logout" then
            if token then sessions[token] = nil end
            sendRedirect(outStream, "/login", { "Set-Cookie: sid=; Path=/; Max-Age=0" })

        elseif path == "/" then
            local qParams = parseFormUrlEncoded(queryStr)
            sendHttp(outStream, 200, "OK", "text/html; charset=UTF-8", renderHomePage(user, qParams["cat"], qParams["q"]))

        elseif path == "/new" then
            if method == "POST" then
                local form = parseFormUrlEncoded(body)
                local cat   = form["category"] or "General"
                local title = form["title"] or ""
                local price = form["price"] or "0"
                local desc  = form["description"] or ""
                local b64   = form["img_b64"] or ""
                local ext   = string.match(form["img_ext"] or "jpg", "^([a-z0-9]+)$") or "jpg"

                local savedImgName = ""
                if #b64 > 16 then
                    local rawImg = base64_decode(b64)
                    if rawImg and #rawImg > 0 then
                        savedImgName = tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999)) .. "." .. ext
                        write_binary(UPLOAD_DIR .. "/" .. savedImgName, rawImg, false)
                    end
                end

                local sql = string.format(
                    "INSERT INTO ads (seller, category, title, price, description, image_file) VALUES ('%s', '%s', '%s', '%s', '%s', '%s');",
                    escSql(user), escSql(cat), escSql(title), escSql(price), escSql(desc), escSql(savedImgName)
                )
                sql_query(DB_PATH, sql)
                log("New ad posted by " .. user .. ": " .. title)
                sendRedirect(outStream, "/")
            else
                sendHttp(outStream, 200, "OK", "text/html; charset=UTF-8", renderNewAdPage(user))
            end

        elseif path == "/ad" then
            local qParams = parseFormUrlEncoded(queryStr)
            sendHttp(outStream, 200, "OK", "text/html; charset=UTF-8", renderAdDetailPage(user, qParams["id"]))

        elseif path == "/reply" and method == "POST" then
            local form  = parseFormUrlEncoded(body)
            local adId  = tonumber(form["ad_id"]) or 0
            local msg   = form["message"] or ""
            local adRows = sql_query(DB_PATH, "SELECT seller FROM ads WHERE id = " .. tostring(adId) .. ";") or {}
            if #adRows > 0 and #msg > 0 then
                local seller = adRows[1].seller
                local sql = string.format(
                    "INSERT INTO replies (ad_id, sender, recipient, message) VALUES (%d, '%s', '%s', '%s');",
                    adId, escSql(user), escSql(seller), escSql(msg)
                )
                sql_query(DB_PATH, sql)
                log("Reply from " .. user .. " to " .. seller .. " on ad #" .. tostring(adId))
            end
            sendRedirect(outStream, "/ad?id=" .. tostring(adId))

        elseif path == "/delete" and method == "POST" then
            local form = parseFormUrlEncoded(body)
            local adId = tonumber(form["id"]) or 0
            local adRows = sql_query(DB_PATH, "SELECT seller, image_file FROM ads WHERE id = " .. tostring(adId) .. ";") or {}
            if #adRows > 0 then
                local ad = adRows[1]
                if user == ad.seller or user == "admin" then
                    if ad.image_file and #ad.image_file > 0 then
                        delete_file(UPLOAD_DIR .. "/" .. ad.image_file)
                    end
                    sql_query(DB_PATH, "DELETE FROM replies WHERE ad_id = " .. tostring(adId) .. ";")
                    sql_query(DB_PATH, "DELETE FROM ads WHERE id = " .. tostring(adId) .. ";")
                    log("Deleted ad #" .. tostring(adId) .. " by " .. user)
                end
            end
            sendRedirect(outStream, "/")

        elseif path == "/inbox" then
            sendHttp(outStream, 200, "OK", "text/html; charset=UTF-8", renderInboxPage(user))

        else
            sendHttp(outStream, 404, "Not Found", "text/plain", "404 Not Found")
        end
    end)

    if not ok then
        log("Client error: " .. tostring(err))
    end
    pcall(function() clientSock:close() end)
end

-- ============================================================================
-- Start Server Loop
-- ============================================================================
local net = network_info()
local ipAddr = (net and net.ip and net.ip ~= "0.0.0.0") and net.ip or "127.0.0.1"
local server = luajava.new(ServerSocket, PORT)

local startMsg = "Classifieds Server running at http://" .. ipAddr .. ":" .. tostring(PORT)
log(startMsg)
toast(startMsg, true)

while true do
    local client = server:accept()
    handleClient(client)
end