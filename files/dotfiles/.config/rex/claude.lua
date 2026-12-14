-- The Claude Code workflow on Rex: the table tying every Claude of `claude agents --json` to its Rex block, the picker
-- and the pins, the cache reminder's list and the focus of the Claude an IDE talks to. Everything here runs on the Rex
-- server; the picker and the reminder are shell UIs (bin/) in floating panes that call the actions below through
-- `rex do`. State lives in $DOT_STATE_DIR/rex/, apart from the older setup's $DOT_STATE_DIR/claude/.
local workspace = require 'workspace'

local TERMINAL = 'com.superlogical.terminal'
local SHELL = TERMINAL .. '.shell'
local HOME = os.getenv 'HOME' or ''
local DEV = HOME .. '/dev'
-- The Q&A Claude runs here (workspace.lua) and in the Rex session `qa`.
local QA_DIR = HOME .. '/.local/share/claude-qa'
local QA_LABEL = 'qa'
local SHELLS = { zsh = true, bash = true, sh = true, fish = true }
local SLOTS = { 1, 2, 3, 4 }
-- The terminal's title carries Claude's status glyph; at most one character (four bytes) and a space.
local GLYPH_MAX = 5

local function trim(text) return (text:gsub('^%s+', ''):gsub('%s+$', '')) end

local function basename(path) return (path:gsub('/+$', ''):match '[^/]*$') end

local function fail(message) error(message, 0) end

-- Files -------------------------------------------------------------------------------------------------------------

-- The io library works in the config (only popen and execute raise), so state files are read and written directly.
local function read_file(path)
    local file = io.open(path, 'r')
    if file == nil then
        return nil
    end
    local text = file:read '*a'
    file:close()
    return text
end

-- Written next to its target and renamed, so a reader (the picker, the notifier) never sees half a file.
local function write_file(path, text)
    local tmp = path .. '.tmp'
    local file = io.open(tmp, 'w')
    if file == nil then
        return false
    end
    file:write(text)
    file:close()
    return os.rename(tmp, path) and true or false
end

-- Same default as DOT_STATE_DIR in statusline.sh and the older scripts. A server that does not get the variable of the
-- login shell reads another directory than the scripts of the panes, so the panes are always handed this value.
local function base_dir()
    local base = os.getenv 'DOT_STATE_DIR'
    if base == nil or base == '' then
        base = (os.getenv 'TMPDIR' or '/tmp') .. '/dot-state'
    end
    return base
end

local function state_dir() return base_dir() .. '/rex' end

local function ensure_state_dirs()
    local dir = state_dir()
    rex.exec { 'mkdir', '-p', dir .. '/expiry', dir .. '/notified', dir .. '/pins', dir .. '/queue' }
end

-- Text -------------------------------------------------------------------------------------------------------------

-- Characters, not bytes: every byte of a multi-byte character but the first is 10xxxxxx.
local function ulen(text)
    local _, continuation = text:gsub('[\128-\191]', '')
    return #text - continuation
end

local function pad(text, width) return text .. string.rep(' ', width - ulen(text)) end

-- Titles and names go into tab-separated lines, so tabs, newlines and other control characters become spaces.
local function clean(text) return (tostring(text or ''):gsub('%c', ' ')) end

-- Drops the status glyph Claude prefixes its title with.
local function bare(title)
    local glyph = title:match '^[^\32-\126]+ '
    if glyph and #glyph <= GLYPH_MAX then
        return title:sub(#glyph + 1)
    end
    return title
end

local function short_path(path)
    if path:sub(1, #DEV + 1) == DEV .. '/' then
        return path:sub(#DEV + 2)
    elseif path == HOME then
        return '~'
    elseif path:sub(1, #HOME + 1) == HOME .. '/' then
        return '~' .. path:sub(#HOME + 1)
    end
    return path
end

local function under(path, dir) return path == dir or path:sub(1, #dir + 1) == dir .. '/' end

-- Clients -----------------------------------------------------------------------------------------------------------

-- The Mac app clients that are connected. `rex client ls` and a bare `client.list` also hold command line clients (the
-- `rex` that runs a script among them) and clients whose connection is `lost` for up to a minute.
local function app_clients()
    local result = rex.call('client.list', { kinds = { 'app' } })
    local found = {}
    local function walk(node)
        if type(node) ~= 'table' then
            return
        end
        if type(node.client_id) == 'string' and node.connection_state ~= 'lost' then
            found[#found + 1] = node
            return
        end
        if node[1] ~= nil then
            for _, child in ipairs(node) do
                walk(child)
            end
        else
            for _, child in pairs(node) do
                walk(child)
            end
        end
    end
    walk(result)
    return found
end

-- The docs give no activity time for a client, so "most recently active" is the one that connected last: by
-- `connected_at` when every client has one of a comparable kind, else the last one listed (`client.list` lists in the
-- order the clients connected).
local function latest_app_client()
    local clients = app_clients()
    local best
    for _, client in ipairs(clients) do
        local at = client.connected_at
        if best == nil then
            best = client
        elseif at ~= nil and type(at) == type(best.connected_at) and at >= best.connected_at then
            best = client
        elseif at == nil or type(at) ~= type(best.connected_at) then
            best = client
        end
    end
    return best and best.client_id
end

-- The client to switch or to show a pane on: the asker of a key, one named by the script that called `rex do` (which
-- has none of its own), else the app that connected last.
local function client_of(ctx, args) return ctx.client_id or args.client or latest_app_client() end

-- The session a client looks at. The docs give no focused session for a client, so it is the one the client attached to
-- last (`connected_at` of `session.list_clients`), or the first listed when the times are missing. nil when the client
-- is attached to none.
local function session_of_client(client_id)
    local best, best_at
    for _, session in ipairs(workspace.list_sessions()) do
        local listed = rex.session.list_clients { session_id = session.session_id }
        for _, client in ipairs(listed and (listed.clients or listed) or {}) do
            if client.client_id == client_id then
                local at = client.connected_at
                if best == nil or (at ~= nil and type(at) == type(best_at) and at > best_at) then
                    best, best_at = session.session_id, at
                end
            end
        end
    end
    return best
end

-- Claude agents ---------------------------------------------------------------------------------------------------

-- The app's server is not started from a login shell and has a minimal PATH, so the native install's directory and
-- Homebrew's are added, and `claude` is looked for there first.
local function exec_path()
    local extra = HOME .. '/.local/bin:/opt/homebrew/bin:/usr/local/bin'
    return extra .. ':' .. (os.getenv 'PATH' or '/usr/bin:/bin:/usr/sbin:/sbin')
end

local function claude_bin()
    for _, dir in ipairs { HOME .. '/.local/bin', '/opt/homebrew/bin', '/usr/local/bin' } do
        local file = io.open(dir .. '/claude', 'r')
        if file then
            file:close()
            return dir .. '/claude'
        end
    end
    return 'claude'
end

-- The sessions `claude agents --json` lists, or nil and the reason. The raw output is kept for the picker's cards.
local function read_agents()
    local result, err = rex.exec({ claude_bin(), 'agents', '--json' }, { env = { PATH = exec_path() }, timeout = 20 })
    if result == nil then
        return nil, tostring(err)
    end
    if result.stdout ~= '' then
        ensure_state_dirs()
        write_file(state_dir() .. '/agents.json', result.stdout)
    end
    if not result.ok then
        return nil, 'claude agents exited with ' .. tostring(result.code)
    end
    local list = rex.json.decode(result.stdout)
    if type(list) ~= 'table' then
        return nil, 'claude agents printed no list'
    end
    return list
end

local function read_parents()
    local parent = {}
    local result = rex.exec { 'ps', '-A', '-o', 'pid=,ppid=' }
    if result ~= nil and result.ok then
        for pid, ppid in result.stdout:gmatch '(%d+)%s+(%d+)' do
            parent[tonumber(pid)] = tonumber(ppid)
        end
    end
    return parent
end

-- Blocks -----------------------------------------------------------------------------------------------------------

-- Every pid anywhere in a `process` result. Its field names are only partly documented (`foreground` has `name`, `cwd`
-- and `pid`; `argv0` is in its resume section), so the shell below the foreground program and its ancestors count too
-- wherever they are.
local function collect_pids(node, found)
    if type(node) ~= 'table' then
        return
    end
    for key, value in pairs(node) do
        if key == 'pid' and type(value) == 'number' then
            found[#found + 1] = value
        elseif type(value) == 'table' then
            collect_pids(value, found)
        end
    end
end

-- Claude Code's foreground program is `claude`, or the version number the native install names its binary by
-- (`2.1.332`); `argv0` is looked at too, since `name` is the file that runs.
local function is_claude_program(foreground)
    for _, field in ipairs { foreground.name, foreground.argv0 } do
        if type(field) == 'string' then
            local name = basename((field:match '^%S+' or ''):gsub('^%-', ''))
            if name == 'claude' or name == 'claude.exe' or name:match '^%d+%.%d+%.%d+[%w%.%-]*$' then
                return true
            end
        end
    end
    return false
end

-- Every block of every session with what is known of its terminal: { id, session_id, session_label, window_id,
-- layer_id, foreground, pids, claude }. A block that is not a terminal, or closed while reading, has no foreground.
local function read_blocks()
    local blocks = {}
    for _, session in ipairs(workspace.list_sessions()) do
        local listed = rex.session.list_blocks { session_id = session.session_id }
        for _, entry in ipairs(listed and (listed.blocks or listed) or {}) do
            local block = {
                id = entry.block_id,
                session_id = session.session_id,
                session_label = session.label or '',
                window_id = entry.window_id,
                layer_id = entry.layer_id,
                pids = {},
            }
            local info = workspace.terminal_call(entry.block_id, 'process')
            if type(info) == 'table' then
                collect_pids(info, block.pids)
                if type(info.foreground) == 'table' then
                    block.foreground = info.foreground
                    block.claude = is_claude_program(info.foreground)
                end
            end
            blocks[#blocks + 1] = block
        end
    end
    return blocks
end

local function block_cwd(block)
    if block.foreground and type(block.foreground.cwd) == 'string' and block.foreground.cwd ~= '' then
        return block.foreground.cwd
    end
    return workspace.block_cwd(block.id) or ''
end

local function block_title(block)
    local result = workspace.terminal_call(block.id, 'title')
    if type(result) == 'table' and type(result.title) == 'string' then
        return result.title
    end
    return ''
end

-- The nearest block whose terminal holds a process on the way up from `pid`, like tmux's walk to a pane's shell.
local function block_of_pid(pid_block, parent, pid)
    local at, hops = tonumber(pid), 0
    while at ~= nil and at > 1 and hops < 64 do
        if pid_block[at] then
            return pid_block[at]
        end
        at = parent[at]
        hops = hops + 1
    end
    return nil
end

-- The project of each directory: its nearest ancestor with a `.git`, else the first directory under ~/dev, else the
-- directory itself. One shell for all of them, and the answers are kept: Lua has no file tests of its own.
local roots = {}

local ROOTS_SH = [[
for p in "$@"; do
  r=$p
  while [ -n "$r" ] && [ ! -e "$r/.git" ]; do r=${r%/*}; done
  printf '%s\t%s\n' "$p" "$r"
done
]]

local function resolve_roots(cwds)
    local missing = { 'sh', '-c', ROOTS_SH, 'sh' }
    for _, cwd in ipairs(cwds) do
        if cwd ~= '' and roots[cwd] == nil then
            roots[cwd] = false
            missing[#missing + 1] = cwd
        end
    end
    if #missing == 4 then
        return
    end
    local result = rex.exec(missing)
    if result ~= nil and result.ok then
        for cwd, root in result.stdout:gmatch '([^\n\t]*)\t([^\n]*)' do
            roots[cwd] = root ~= '' and root or false
        end
    end
end

local function project_of(cwd)
    if cwd == '' then
        return ''
    end
    local root = roots[cwd]
    if not root then
        if under(cwd, DEV) and cwd ~= DEV then
            root = DEV .. '/' .. cwd:sub(#DEV + 2):match '^[^/]*'
        else
            root = cwd
        end
    end
    return short_path(root)
end

-- The Claude table -------------------------------------------------------------------------------------------------

-- States: 0 waiting on the user, 1 working, 2 idle, 3 unknown. `status` first, then `state == blocked`.
local function state_of(agent)
    if agent.status == 'waiting' then
        return 0
    elseif agent.status == 'busy' then
        return 1
    elseif agent.status == 'idle' then
        return 2
    elseif agent.state == 'blocked' then
        return 0
    end
    return 3
end

-- Rows of every Claude as { state, block, session, short, label, title, cwd, window_id, project }, from one `claude
-- agents`, the blocks of every session and one `ps`. A session is tied to the block whose terminal holds a process
-- that is an ancestor of the session's pid (or the pid itself). A background session runs in a daemon worker outside
-- any block; the block that shows it runs a client only, whose title Claude sets to the session's name, so it is
-- merged with the one background session whose name and cwd match, when unique on both sides. A Claude block no
-- session was tied to is a row of its own, state unknown. The Q&A Claude (a block in session `qa`, or a Claude with its
-- cwd) is claimed and left out: it does not carry DOT_CLAUDE_QA once Rex has resumed it.
--
-- `ok` is false when `claude agents` failed: the sessions are then missing, and the Claude blocks are listed as
-- unknown. `blocks`, `pid_block` and `parent` serve the callers that need the layout or a pid; `qa` holds the ids of the
-- Q&A sessions.
local function build_table()
    local agents, agents_err = read_agents()
    local blocks = read_blocks()
    local parent = read_parents()

    local pid_block = {}
    local by_id = {}
    for _, block in ipairs(blocks) do
        by_id[block.id] = block
        for _, pid in ipairs(block.pids) do
            if pid_block[pid] == nil then
                pid_block[pid] = block
            end
        end
    end

    local rows, qa, clients, background = {}, {}, {}, {}
    local claimed = {}

    for _, agent in ipairs(agents or {}) do
        local session = agent.sessionId or ''
        local block = block_of_pid(pid_block, parent, agent.pid)
        if block and claimed[block.id] then
            block = nil
        end
        local cwd = type(agent.cwd) == 'string' and agent.cwd or ''
        local is_qa = under(cwd, QA_DIR) or (block ~= nil and block.session_label:lower() == QA_LABEL)
        if block then
            claimed[block.id] = true
        end
        if is_qa then
            qa[session] = true
        elseif block then
            local title = block_title(block)
            rows[#rows + 1] = {
                state = state_of(agent),
                block = block.id,
                session = session,
                short = agent.id or '',
                label = block.session_label,
                title = title ~= '' and title or clean(agent.name),
                cwd = block_cwd(block),
                window_id = block.window_id,
                session_id = block.session_id,
            }
        else
            background[#background + 1] = {
                state = state_of(agent),
                session = session,
                short = agent.id or '',
                name = type(agent.name) == 'string' and agent.name or '',
                cwd = cwd,
            }
        end
    end

    -- Claude blocks no session was tied to: clients of a background session, or a Claude `claude agents` does not list.
    local wanted = {}
    for _, block in ipairs(blocks) do
        if block.claude and not claimed[block.id] then
            claimed[block.id] = true
            local cwd = block_cwd(block)
            if block.session_label:lower() ~= QA_LABEL and not under(cwd, QA_DIR) then
                local title = block_title(block)
                local key = cwd .. '\0' .. bare(title)
                wanted[key] = (wanted[key] or 0) + 1
                clients[#clients + 1] = { block = block, cwd = cwd, title = title, key = key }
            end
        end
    end
    local named = {}
    for _, bg in ipairs(background) do
        if bg.name ~= '' then
            local key = bg.cwd .. '\0' .. bg.name
            named[key] = (named[key] or 0) + 1
        end
    end

    local merged = {}
    for _, bg in ipairs(background) do
        local key = bg.cwd .. '\0' .. bg.name
        local client
        if bg.name ~= '' and named[key] == 1 and wanted[key] == 1 then
            for _, candidate in ipairs(clients) do
                if candidate.key == key then
                    client = candidate
                end
            end
        end
        if client then
            merged[client] = true
            rows[#rows + 1] = {
                state = bg.state,
                block = client.block.id,
                session = bg.session,
                short = bg.short,
                label = client.block.session_label,
                title = client.title,
                cwd = client.cwd,
                window_id = client.block.window_id,
                session_id = client.block.session_id,
            }
        else
            rows[#rows + 1] = {
                state = bg.state,
                session = bg.session,
                short = bg.short ~= '' and bg.short or bg.session:match '^[^-]*',
                title = bg.name,
                cwd = bg.cwd,
            }
        end
    end
    for _, client in ipairs(clients) do
        if not merged[client] then
            rows[#rows + 1] = {
                state = 3,
                block = client.block.id,
                session = '',
                short = '',
                label = client.block.session_label,
                title = client.title,
                cwd = client.cwd,
                window_id = client.block.window_id,
                session_id = client.block.session_id,
            }
        end
    end

    local cwds = {}
    for _, row in ipairs(rows) do
        cwds[#cwds + 1] = row.cwd
    end
    resolve_roots(cwds)
    for _, row in ipairs(rows) do
        row.title = clean(row.title)
        row.project = project_of(row.cwd)
        row.short_cwd = short_path(row.cwd)
    end

    return {
        ok = agents ~= nil,
        error = agents_err,
        rows = rows,
        qa = qa,
        blocks = blocks,
        by_id = by_id,
        pid_block = pid_block,
        parent = parent,
    }
end

-- The snapshot is the table of the last build, kept for a picker that opens or reloads without a `claude agents`.
local function save_snapshot(built)
    ensure_state_dirs()
    local text = rex.json.encode { ok = built.ok, rows = built.rows }
    if text then
        write_file(state_dir() .. '/table.json', text)
    end
end

local function load_snapshot()
    local text = read_file(state_dir() .. '/table.json')
    local snapshot = text and rex.json.decode(text)
    if type(snapshot) ~= 'table' then
        return nil
    end
    snapshot.rows = snapshot.rows or {}
    return snapshot
end

-- A fresh table, or the last snapshot (nil when there is none yet).
local function get_table(source)
    if source == 'snapshot' then
        return load_snapshot()
    end
    local built = build_table()
    save_snapshot(built)
    return built
end

-- Drops the expiry and reminder files of sessions that are gone. Not when `claude agents` failed: every session would
-- look gone. The Q&A Claude's files go too, as it is never listed; its status line rewrites its expiry file.
local function prune(built)
    if not built.ok then
        return
    end
    local live = {}
    for _, row in ipairs(built.rows) do
        if row.session ~= '' then
            live[row.session] = true
        end
    end
    local dir = state_dir()
    for _, kind in ipairs { 'expiry', 'notified' } do
        local result = rex.exec { 'ls', '-1', dir .. '/' .. kind }
        if result ~= nil and result.ok then
            for name in result.stdout:gmatch '[^\n]+' do
                if not live[name] then
                    os.remove(dir .. '/' .. kind .. '/' .. name)
                end
            end
        end
    end
end

-- Pins -------------------------------------------------------------------------------------------------------------

-- Slot -> { kind = 'session' | 'block', id, title } from pins/<n>, one tab-separated line each.
local function read_pins()
    local pins = {}
    for _, slot in ipairs(SLOTS) do
        local text = read_file(state_dir() .. '/pins/' .. slot)
        local kind, id, title = (text or ''):match '^([^\t\n]+)\t([^\t\n]+)\t([^\n]*)'
        if kind then
            pins[slot] = { kind = kind, id = id, title = title }
        end
    end
    return pins
end

local function clear_pin(slot) os.remove(state_dir() .. '/pins/' .. slot) end

local function write_pin(slot, kind, id, title)
    write_file(state_dir() .. '/pins/' .. slot, kind .. '\t' .. id .. '\t' .. clean(title) .. '\n')
end

local function find_row(rows, field, value)
    for _, row in ipairs(rows) do
        if value ~= nil and value ~= '' and row[field] == value then
            return row
        end
    end
    return nil
end

local function pin_slot_of(pins, row)
    for _, slot in ipairs(SLOTS) do
        local pin = pins[slot]
        if pin then
            if row.session ~= '' and pin.kind == 'session' and pin.id == row.session then
                return slot
            elseif row.session == '' and pin.kind == 'block' and pin.id == row.block then
                return slot
            end
        end
    end
    return nil
end

-- Rows for fzf ------------------------------------------------------------------------------------------------------

local function cache_of(session, now)
    local text = session ~= '' and read_file(state_dir() .. '/expiry/' .. session) or nil
    local expires = tonumber((text or ''):match '^(%d+)')
    if expires == nil then
        return '-'
    elseif expires > now then
        return string.format('%dm', math.ceil((expires - now) / 60))
    end
    return 'cold'
end

local ESC = '\27'

-- fzf lines, tab-separated: the key of the row (its block id, or `bg:<short>` for a session in no block), its session
-- id, the text to show. The first line is the column header. Colors as in the older picker: state dot yellow 33 waiting,
-- red 31 working, green 32 idle, grey 90 for a Claude without a session.
local function render_rows(snapshot)
    local rows = {}
    for _, row in ipairs(snapshot.rows) do
        rows[#rows + 1] = row
    end
    -- Claudes in a block first, background sessions last; within each by project.
    table.sort(rows, function(a, b)
        local ga, gb = a.block and 0 or 1, b.block and 0 or 1
        if ga ~= gb then
            return ga < gb
        end
        if a.project:lower() ~= b.project:lower() then
            return a.project:lower() < b.project:lower()
        end
        return bare(a.title):lower() < bare(b.title):lower()
    end)

    local pins = read_pins()
    local now = os.time()
    local title_w, project_w = ulen 'TITLE', ulen 'PROJECT'
    local cells = {}
    for _, row in ipairs(rows) do
        local cell = {
            row = row,
            title = bare(row.title),
            session = row.block and row.label or ('◌ bg ' .. row.short),
            cache = cache_of(row.session, now),
        }
        local slot = pin_slot_of(pins, row)
        cell.pin = slot and (' ' .. slot) or ''
        title_w = math.max(title_w, ulen(cell.title))
        project_w = math.max(project_w, ulen(row.project))
        cells[#cells + 1] = cell
    end

    local notice = ''
    if not snapshot.ok then
        notice = '   ' .. ESC .. '[31mclaude agents failed: the list is incomplete' .. ESC .. '[0m'
    elseif #cells == 0 then
        notice = '   no Claudes'
    end
    local lines = {
        string.format(
            '-\t-\tSTATE  PIN  CACHE  %s  %s  SESSION%s',
            pad('TITLE', title_w),
            pad('PROJECT', project_w),
            notice
        ),
    }
    for _, cell in ipairs(cells) do
        local row = cell.row
        local color = ({ [0] = 33, [1] = 31, [2] = 32 })[row.state] or 90
        local dot = row.state == 3 and '?' or '●'
        local session = row.block and cell.session or (ESC .. '[2m' .. cell.session .. ESC .. '[0m')
        lines[#lines + 1] = string.format(
            '%s\t%s\t  %s[%dm%s%s[0m    %-3s  %-5s  %s  %s  %s',
            row.block or ('bg:' .. row.short),
            row.session,
            ESC,
            color,
            dot,
            ESC,
            cell.pin,
            cell.cache,
            pad(cell.title, title_w),
            pad(row.project, project_w),
            session
        )
    end
    return table.concat(lines, '\n')
end

-- Messages ----------------------------------------------------------------------------------------------------------

-- The result of every action carries its message; a person at a key or the palette also gets it as a list to read. A
-- script (the picker, the notifier) gets the failure without a prompt it would have to wait on.
local function say(ctx, message, ok)
    if ctx.origin == 'key' or ctx.origin == 'palette' then
        workspace.message(message)
    end
    return { ok = ok and true or false, message = message }
end

-- Picker and rows ---------------------------------------------------------------------------------------------------

-- The timestamp the picker log starts from, in milliseconds. Lua has no clock finer than a second, so it is asked of
-- perl (on macOS and Linux alike); only when DOT_PICKER_TIMING is set in the server's environment.
local function now_ms()
    local result = rex.exec { 'perl', '-MTime::HiRes=time', '-e', 'printf "%.0f", time * 1000' }
    return result ~= nil and result.ok and trim(result.stdout) or nil
end

rex.action {
    name = 'dot_claude_picker',
    title = 'Claude picker',
    run = function(ctx)
        local env = { DOT_STATE_DIR = base_dir(), DOT_REX_CLIENT = ctx.client_id }
        if os.getenv 'DOT_PICKER_TIMING' == '1' then
            env.DOT_PICKER_TIMING = '1'
            env.DOT_PICKER_KEY_MS = now_ms()
        end
        local result, err = workspace.float(ctx, {
            command = { 'sh', workspace.config_dir() .. '/bin/claude_picker.sh' },
            cwd = HOME,
            env = env,
            bounds = { 0.06, 0.08, 0.88, 0.84 },
        })
        if result == nil then
            fail('Could not open the picker: ' .. tostring(err))
        end
    end,
}

-- The rows of the picker. `source` is `snapshot` (the last table, no process at all) or `fresh` (a new table, which
-- also becomes the snapshot and prunes the files of gone sessions). The result is { text, ok }; `rex do` prints it as
-- JSON, so the picker decodes it with one `jq`.
rex.action {
    name = 'dot_claude_rows',
    title = 'Claude picker rows',
    args = { source = 'string' },
    run = function(_, args)
        local built = get_table(args.source)
        if built == nil then
            -- No snapshot yet: the first frame is empty and fills on reload.
            return { text = '', ok = true }
        end
        if args.source == 'fresh' then
            prune(built)
        end
        return { text = render_rows(built), ok = built.ok }
    end,
}

rex.action {
    name = 'dot_claude_focus',
    title = 'Focus a Claude block',
    args = { block = 'string', client = 'string?' },
    run = function(ctx, args)
        local ok, reason = workspace.focus_block(args.block, client_of(ctx, args))
        if not ok then
            return say(ctx, 'Could not focus the Claude: ' .. reason, false)
        end
        return { ok = true }
    end,
}

-- Pins ------------------------------------------------------------------------------------------------------------

-- A table to pin from or look a pin up in. The picker passes `source = snapshot`: a pin must not wait for `claude
-- agents`. nil when there is no snapshot.
local function table_for(args) return get_table(args.source or 'fresh') end

rex.action {
    name = 'dot_claude_pin',
    title = 'Pin the Claude of this block',
    args = { slot = 'integer', block = 'string?', source = 'string?' },
    run = function(ctx, args)
        local slot = args.slot
        if slot < 1 or slot > 4 then
            return say(ctx, 'pin: the slot is 1 to 4', false)
        end
        local built = table_for(args)
        if built == nil or not built.ok then
            return say(ctx, 'pin: claude agents failed', false)
        end
        local row = find_row(built.rows, 'block', args.block or ctx.block_id)
        if row == nil then
            return say(ctx, 'pin: no Claude in this block', false)
        end
        local kind, id = 'block', row.block
        if row.session ~= '' then
            kind, id = 'session', row.session
        end
        ensure_state_dirs()
        -- A target sits in at most one slot: pinning it moves it.
        for other, pin in pairs(read_pins()) do
            if other ~= slot and pin.kind == kind and pin.id == id then
                clear_pin(other)
            end
        end
        local title = bare(row.title)
        write_pin(slot, kind, id, title)
        return say(ctx, 'pin ' .. slot .. ': ' .. title, true)
    end,
}

-- `target` is a session id or a block id, like the older script's session or pane: the pin of that session, or the one
-- of the session shown in that block, or its own block pin.
rex.action {
    name = 'dot_claude_unpin',
    title = 'Unpin a Claude',
    args = { target = 'string' },
    run = function(ctx, args)
        local snapshot = load_snapshot()
        if snapshot == nil or not snapshot.ok then
            return say(ctx, 'unpin: claude agents failed', false)
        end
        local shown = find_row(snapshot.rows, 'block', args.target)
        local session = shown and shown.session or ''
        for slot, pin in pairs(read_pins()) do
            if pin.id == args.target or (session ~= '' and pin.kind == 'session' and pin.id == session) then
                clear_pin(slot)
            end
        end
        return { ok = true }
    end,
}

rex.action {
    name = 'dot_claude_jump',
    title = 'Jump to a pinned Claude',
    args = { slot = 'integer' },
    run = function(ctx, args)
        local pin = read_pins()[args.slot]
        if pin == nil then
            return say(ctx, 'pin ' .. args.slot .. ': empty', false)
        end
        local built = get_table 'fresh'
        if not built.ok then
            return say(ctx, 'pin: claude agents failed', false)
        end
        local row = find_row(built.rows, pin.kind == 'session' and 'session' or 'block', pin.id)
        if row == nil then
            clear_pin(args.slot)
            return say(ctx, 'pin ' .. args.slot .. ': ' .. pin.title .. ' is gone', false)
        end
        if row.block == nil then
            return say(
                ctx,
                'pin '
                    .. args.slot
                    .. ': '
                    .. pin.title
                    .. ' runs in the background (claude attach '
                    .. row.short
                    .. ')',
                false
            )
        end
        -- The slot is kept: the table just listed the block, so a failure is most likely a missing client.
        local ok, reason = workspace.focus_block(row.block, client_of(ctx, args))
        if not ok then
            return say(ctx, 'pin ' .. args.slot .. ': ' .. reason, false)
        end
        return { ok = true }
    end,
}

-- Cache reminder ----------------------------------------------------------------------------------------------------

-- For the reminder list and notification of cache_notify.sh: one line per session id of `ids` (comma-separated),
-- `id TAB block TAB where TAB title TAB kind`. Kind is `ok`, `qa` (the Q&A Claude, which gets no reminder), `gone` (a
-- session no longer listed) or `unknown` when `claude agents` failed. `where` is the Rex session of the block, or `◌ bg
-- <short>` for a session with no block.
rex.action {
    name = 'dot_claude_describe',
    title = 'Describe Claude sessions',
    args = { ids = 'string' },
    run = function(_, args)
        local built = build_table()
        local lines = {}
        for id in args.ids:gmatch '[^,]+' do
            local row = find_row(built.rows, 'session', id)
            local line
            if row then
                line =
                    { id, row.block or '', row.block and row.label or ('◌ bg ' .. row.short), bare(row.title), 'ok' }
            else
                local kind = built.qa[id] and 'qa' or (built.ok and 'gone' or 'unknown')
                line = { id, '', '◌ bg ' .. id:match '^[^-]*', id:match '^[^-]*', kind }
            end
            lines[#lines + 1] = table.concat(line, '\t')
        end
        return { text = table.concat(lines, '\n'), ok = built.ok }
    end,
}

-- Opens the reminder list in a floating pane on the active window of the client: cache_notify.sh's own `--popup` mode.
-- The session of the call is only the fallback, as it is not the one the client looks at.
-- The script that asks for it passes the file the pane answers in; the pane is as tall as the list (cells of a
-- window about 40 rows high, which is a guess to adjust on the Mac).
rex.action {
    name = 'dot_claude_remind',
    title = 'Show the Claude cache reminders',
    args = { rows = 'integer', answer = 'string', client = 'string?' },
    run = function(ctx, args)
        local client = client_of(ctx, args)
        local session_id = client and session_of_client(client) or ctx.session_id
        if session_id == nil then
            fail 'No session to show the reminders in'
        end
        local height = math.min(0.8, 0.18 + 0.03 * args.rows)
        local result, err = workspace.float({ session_id = session_id }, {
            command = {
                'sh',
                workspace.config_dir() .. '/bin/cache_notify.sh',
                '--popup',
                args.answer,
                tostring(args.rows),
            },
            cwd = HOME,
            env = { DOT_STATE_DIR = base_dir(), DOT_REX_CLIENT = client },
            bounds = { 0.2, (1 - height) / 2, 0.6, height },
        })
        if result == nil then
            fail('Could not open the reminders: ' .. tostring(err))
        end
    end,
}

-- Focus for the IDE ------------------------------------------------------------------------------------------------

local function leaf_blocks(ctx, block)
    local windows = workspace.tiled_windows(block.session_id)
    for _, window in ipairs(windows or {}) do
        if window.tree and window.window_id == block.window_id then
            return workspace.leaves(window.tree)
        end
    end
    return nil
end

-- Focuses the Claude of the IDE: the one connected to its port (`pids` holds every pid lsof finds on that connection,
-- comma-separated), else a Claude block of the tab of `ctx.block_id`, else starts `c` in an idle shell block of the
-- tab, else splits one off to the right running `zsh -ic c`. Run by bin/focus_claude.sh with `-b "$REX_BLOCK"`.
rex.action {
    name = 'dot_claude_ide',
    title = 'Focus the Claude of the IDE',
    args = { pids = 'string?', client = 'string?' },
    run = function(ctx, args)
        local client = client_of(ctx, args)
        local built = build_table()
        local claude_rows = {}
        for _, row in ipairs(built.rows) do
            if row.block then
                claude_rows[row.block] = row
            end
        end

        local function focus(block_id)
            local ok, reason = workspace.focus_block(block_id, client)
            if not ok then
                fail('Could not focus the Claude: ' .. reason)
            end
            return { block = block_id }
        end

        for pid in (args.pids or ''):gmatch '%d+' do
            local block = block_of_pid(built.pid_block, built.parent, pid)
            if block and claude_rows[block.id] then
                return focus(block.id)
            end
        end

        local here = built.by_id[ctx.block_id]
        if here == nil then
            fail 'This block is not known to the Claude table'
        end
        local tab = leaf_blocks(ctx, here)
        if tab == nil then
            fail 'Could not read the layout of this tab'
        end
        for _, id in ipairs(tab) do
            if claude_rows[id] then
                return focus(id)
            end
        end
        for _, id in ipairs(tab) do
            local block = built.by_id[id]
            if block and block.foreground and SHELLS[basename((tostring(block.foreground.name):gsub('^%-', '')))] then
                workspace.terminal_call(id, 'input', { parts = { { text = 'c' }, { key = 'enter' } } })
                return focus(id)
            end
        end

        local result, err = rex.session.new_split {
            session_id = here.session_id,
            anchor_id = here.id,
            direction = 'horizontal',
            side = 'after',
            layout = rex.layout.block {
                flavor = SHELL,
                options = { command = { 'zsh', '-ic', 'c' }, cwd = block_cwd(here) },
            },
            focus = true,
        }
        if result == nil then
            fail('Could not start Claude: ' .. tostring(err))
        end
        return { split = true }
    end,
}
