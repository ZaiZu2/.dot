-- Workspace actions, the navigation key function and the helpers the Claude module (claude.lua) builds on. Everything
-- here runs on the Rex server, so shell-outs go through rex.exec (io.popen and os.execute raise errors).
local M = {}

local TERMINAL = 'com.superlogical.terminal'
local SHELL = TERMINAL .. '.shell'
local HOME = os.getenv 'HOME' or ''
local DEV = HOME .. '/dev'
local QA_DIR = HOME .. '/.local/share/claude-qa'
local QA_COMMAND = { 'claude', '--model', 'sonnet', '--effort', 'medium' }
-- Programs that count as a shell prompt for cd all panes, and programs that get the navigation keys themselves. A
-- nested multiplexer is one of them, as it has its own navigation to nvim; the cost is that the keys cannot leave its
-- block.
local SHELLS = { zsh = true, bash = true, sh = true, fish = true }
local NAVIGATORS = { nvim = true, vim = true, ['tmux'] = true }
-- Directory name of the setup sessions: session label and project path.
local FIXED_SESSIONS = {
    { label = 'ps', dir = HOME .. '/dev/ps-reporting' },
    { label = 'prime', dir = HOME .. '/dev/prime_portal' },
    { label = 'fa', dir = HOME .. '/dev/fa-absa' },
    { label = 'dotfiles', dir = HOME .. '/.dot' },
}

-- The init.lua directory; the reload binding and the theme import need an absolute path inside it.
local function config_dir()
    local file = os.getenv 'REX_CONFIG'
    if file and file ~= '' then
        return (file:gsub('/[^/]*$', ''))
    end
    local base = os.getenv 'XDG_CONFIG_HOME'
    if not base or base == '' then
        base = HOME .. '/.config'
    end
    return base .. '/rex'
end

local function trim(text) return (text:gsub('^%s+', ''):gsub('%s+$', '')) end

local function basename(path) return (path:gsub('/+$', ''):match '[^/]*$') end

local function shell_quote(text) return "'" .. text:gsub("'", [['\'']]) .. "'" end

local function exec_ok(argv, opts)
    local result = rex.exec(argv, opts)
    return result ~= nil and result.ok, result
end

local function fail(message) error(message, 0) end

-- Block ids: terminal calls ------------------------------------------------------------------------------------------

-- A terminal method call that never raises: a block closed mid-call answers nil, and every caller treats that as "not
-- known".
local function terminal_call(block_id, method, args)
    local ok, result = pcall(function()
        local handle = rex.block(block_id, TERMINAL)
        if handle == nil then
            return nil
        end
        return handle:call(method, args or {})
    end)
    if ok then
        return result
    end
    return nil
end

local function process_info(block_id)
    local info = terminal_call(block_id, 'process')
    return info and info.foreground
end

--- The name of the foreground program of a terminal block, or nil when it cannot be read.
function M.foreground(block_id)
    local foreground = process_info(block_id)
    if type(foreground) ~= 'table' or type(foreground.name) ~= 'string' then
        return nil
    end
    -- A login shell is reported as `-zsh` by some systems.
    return basename((foreground.name:gsub('^%-', '')))
end

local function url_to_path(url)
    local path = url:match '^file://[^/]*(/.*)$' or url
    return (path:gsub('%%(%x%x)', function(hex) return string.char(tonumber(hex, 16)) end))
end

-- The OS-reported cwd of the foreground process first: `pwd` is only filled by shells with directory reporting set up
-- and says nothing for a program like nvim. The cost is that a short-lived foreground child (fzf, a pager) shows its
-- own cwd, which is the same directory in practice.
local function block_cwd(block_id)
    local foreground = process_info(block_id)
    if type(foreground) == 'table' and type(foreground.cwd) == 'string' and foreground.cwd ~= '' then
        return foreground.cwd
    end
    local reported = terminal_call(block_id, 'pwd')
    if type(reported) == 'string' then
        return url_to_path(reported)
    end
    if type(reported) == 'table' then
        for _, key in ipairs { 'pwd', 'path', 'cwd', 'url' } do
            if type(reported[key]) == 'string' then
                return url_to_path(reported[key])
            end
        end
    end
    return nil
end

-- Layout reading ----------------------------------------------------------------------------------------------------

-- Turns a node of `session.view` into { leaf = block_id } or { dir, before, after }. The view's node field names are
-- not given in the docs, so this accepts the layout language the create calls use (`block` / `split` nodes with
-- `before`, `after`, `direction`) and a flat `block_id`. A shape it does not know yields nil and the actions that need
-- the layout say so instead of acting on a guess.
local function normalize(node)
    if type(node) ~= 'table' then
        return nil
    end
    if type(node.split) == 'table' then
        return normalize(node.split)
    end
    if node.before and node.after then
        local before, after = normalize(node.before), normalize(node.after)
        if before and after then
            return { dir = node.direction, before = before, after = after }
        end
        return nil
    end
    local id = node.block_id
    if id == nil and type(node.block) == 'table' then
        id = node.block.block_id
    end
    if id == nil and type(node.block) == 'string' then
        id = node.block
    end
    if type(id) == 'string' then
        return { leaf = id }
    end
    for _, key in ipairs { 'layout', 'root', 'tree', 'node' } do
        if node[key] then
            local found = normalize(node[key])
            if found then
                return found
            end
        end
    end
    return nil
end

local function leaves(tree, acc)
    acc = acc or {}
    if tree.leaf then
        acc[#acc + 1] = tree.leaf
    else
        leaves(tree.before, acc)
        leaves(tree.after, acc)
    end
    return acc
end

local function first_leaf(tree)
    while not tree.leaf do
        tree = tree.before
    end
    return tree.leaf
end

-- The tiled layer of every window of a session: { { window_id, tree }, ... }. Floating layers are left out, so a pane
-- operation never touches a popup.
local function tiled_windows(session_id)
    local view, err = rex.session.view { session_id = session_id }
    if view == nil then
        return nil, err
    end
    local windows = {}
    for _, window in ipairs(view.windows or {}) do
        local layer = window
        for _, candidate in ipairs(window.layers or {}) do
            if candidate.kind == 'tiled' then
                layer = candidate
            end
        end
        windows[#windows + 1] = { window_id = window.window_id or window.id, tree = normalize(layer) }
    end
    return windows
end

local function contains(tree, block_id)
    if tree == nil then
        return false
    end
    for _, id in ipairs(leaves(tree)) do
        if id == block_id then
            return true
        end
    end
    return false
end

-- The window that holds a block. A block of a floating layer is not in a tiled tree, so it is looked up in
-- `list_blocks`, whose entries carry a `window_id`; its array is assumed to be `blocks`.
local function window_of(session_id, block_id)
    local windows = tiled_windows(session_id)
    for _, window in ipairs(windows or {}) do
        if contains(window.tree, block_id) then
            return window.window_id
        end
    end
    local listed = rex.session.list_blocks { session_id = session_id }
    for _, block in ipairs(listed and (listed.blocks or listed) or {}) do
        if block.block_id == block_id then
            return block.window_id
        end
    end
    return nil
end

local function tree_of(session_id, window_id)
    for _, window in ipairs(tiled_windows(session_id) or {}) do
        if window.window_id == window_id then
            return window.tree
        end
    end
    return nil
end

-- Sessions ----------------------------------------------------------------------------------------------------------

local function list_sessions()
    local result, err = rex.call 'session.list'
    if result == nil then
        fail('Could not list the sessions: ' .. tostring(err))
    end
    return result.sessions or result
end

-- The helpers claude.lua builds on.
M.terminal_call = terminal_call
M.block_cwd = block_cwd
M.window_of = window_of
M.tiled_windows = tiled_windows
M.leaves = leaves
M.list_sessions = list_sessions
M.config_dir = config_dir

local function find_session(label)
    for _, session in ipairs(list_sessions()) do
        if session.label and session.label:lower() == label:lower() then
            return session
        end
    end
    return nil
end

local function create_session(label)
    local result, err = rex.call('session.create', { label = label })
    if result == nil or result.session_id == nil then
        fail('Could not create session ' .. label .. ': ' .. tostring(err))
    end
    return result.session_id
end

local function shell_block(options) return rex.layout.block { flavor = SHELL, options = options } end

-- 25/50/25 is a nesting of two splits: the first pane gets a quarter, the second pane half of the rest's three
-- quarters. `right_input` is typed into the right pane once its shell starts.
local function three_pane_layout(dir, right_input)
    return rex.layout.horizontal(
        0.25,
        shell_block { cwd = dir },
        rex.layout.horizontal(2 / 3, shell_block { cwd = dir }, shell_block { cwd = dir, initial_input = right_input })
    )
end

-- The label of a project tab: the directory name, or `<repo>/<worktree>` for a linked worktree. A linked worktree has
-- a `.git` file instead of a directory, and its repository is named by the common git dir. One git call per project is
-- accepted for a label that does not depend on how the worktrees are laid out.
local LABEL_SH = [[
p=$1
if [ -f "$p/.git" ]; then
  common=$(git -C "$p" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || common=
  case "$common" in
    */.git) repo=$(basename "$(dirname "$common")") ;;
    '') repo= ;;
    *) repo=$(basename "$common" .git) ;;
  esac
  if [ -n "$repo" ]; then printf '%s/%s' "$repo" "$(basename "$p")"; exit 0; fi
fi
basename "$p"
]]

local function project_label(path)
    local ok, result = exec_ok { 'sh', '-c', LABEL_SH, 'sh', path }
    if ok and trim(result.stdout) ~= '' then
        return trim(result.stdout)
    end
    return basename(path)
end

-- Opens a tab with the three-pane layout in an existing session, focuses its middle pane and returns its window id.
-- The pane ids are taken in layout order (left, middle, right), the order `block_ids` is assumed to follow.
local function open_project_window(session_id, dir, label, right_input)
    local window, err = rex.session.new_window {
        session_id = session_id,
        window_label = label,
        layout = three_pane_layout(dir, right_input),
        focus = true,
    }
    if window == nil then
        fail('Could not open ' .. label .. ': ' .. tostring(err))
    end
    local middle = window.block_ids and window.block_ids[2]
    if middle then
        rex.session.focus_block { session_id = session_id, block_id = middle }
    end
    return window.window_id
end

-- `client_id` is for an action run from the CLI, which has no client of its own; without it the call goes to the
-- client of the action's context.
local function select_session(session_id, window_id, client_id)
    return rex.client.perform {
        client_id = client_id,
        action = 'session.select',
        args = { session_id = session_id, window_id = window_id },
    }
end

--- Opens a one-row list showing `text`. Only works from an action's own `run`, like every prompt.
function M.message(text) rex.ui.pick { title = 'Rex setup', items = { { id = 'message', title = text } } } end

--- Switches the client to the block's session and tab and focuses the block. `client_id` names the client to switch when
--- the call has none of its own (an action run by `rex do`). Returns true, or false and the reason.
function M.focus_block(block_id, client_id)
    local ok, handle = pcall(rex.block, block_id)
    if not ok or handle == nil then
        return false, 'the block is gone'
    end
    local window_id = window_of(handle.session_id, block_id)
    local _, err = select_session(handle.session_id, window_id, client_id)
    if err ~= nil then
        return false, 'no Rex client to switch: ' .. tostring(err)
    end
    -- A detached block has a session to switch to but cannot take focus.
    local _, focus_err = rex.session.focus_block { session_id = handle.session_id, block_id = block_id }
    if focus_err ~= nil then
        return false, 'the block cannot be focused: ' .. tostring(focus_err)
    end
    return true
end

--- Opens a floating pane in the context's window. `opts`: `command` (list), `cwd`, `env` (name -> value), `bounds`
--- ({ x, y, w, h } fractions of the window).
function M.float(ctx, opts)
    local command = opts.command
    if opts.env and command then
        -- The terminal options document no environment field, so the variables go through env(1).
        local names = {}
        for name in pairs(opts.env) do
            names[#names + 1] = name
        end
        table.sort(names)
        local wrapped = { 'env' }
        for _, name in ipairs(names) do
            wrapped[#wrapped + 1] = name .. '=' .. opts.env[name]
        end
        for _, part in ipairs(command) do
            wrapped[#wrapped + 1] = part
        end
        command = wrapped
    end
    return rex.session.new_layer {
        session_id = ctx.session_id,
        bounds = opts.bounds or { 0.15, 0.25, 0.7, 0.5 },
        layout = shell_block { command = command, cwd = opts.cwd },
        focus = true,
    }
end

-- Settings ----------------------------------------------------------------------------------------------------------

-- The only Mac app client, for an action run from the CLI, where no client is attached to the call. A guess at the
-- shape of `client.list`: every table with a `client_id` counts, and anything but exactly one is refused.
local function app_client_id()
    local result = rex.call('client.list', { kinds = { 'app' } })
    local found = {}
    local function walk(node)
        if type(node) ~= 'table' then
            return
        end
        if type(node.client_id) == 'string' then
            found[#found + 1] = node.client_id
        end
        for _, child in pairs(node) do
            walk(child)
        end
    end
    walk(result)
    if #found == 1 then
        return found[1]
    end
    return nil
end

-- Applies settings.lua, read from disk on every run so an edit counts before the config is reloaded.
local function apply_settings(ctx)
    package.loaded.settings = nil
    local settings = require 'settings'
    local client_id = ctx.client_id or app_client_id()
    if client_id == nil then
        fail 'No Rex app client to apply the settings to'
    end

    local failed = {}
    local function perform(action, args)
        local _, err = rex.client.perform { client_id = client_id, action = action, args = args }
        if err ~= nil then
            failed[#failed + 1] = action .. ': ' .. tostring(err)
        end
    end

    perform('client.theme.import', { path = config_dir() .. '/' .. settings.theme_file })
    for _, setting in ipairs(settings.settings) do
        perform(setting[1], { value = setting[2] })
    end

    if #failed == 0 then
        return { applied = #settings.settings }
    end
    local report = 'Could not apply: ' .. table.concat(failed, '; ')
    -- A person at a key or the palette gets a list to read; a script or the CLI gets the failure.
    if ctx.origin == 'key' or ctx.origin == 'palette' then
        M.message(report)
        return { failed = failed }
    end
    fail(report)
end

rex.action {
    name = 'dot_apply_settings',
    title = 'Apply the Rex settings',
    description = 'Imports the Kanagawa Wave theme and applies settings.lua to the Mac app.',
    run = apply_settings,
}

-- The reload is queued, so it runs after the settings are applied: a reload while an action runs makes that action
-- fail. The outcome is the same as reloading first, because the settings are read from disk.
rex.action {
    name = 'dot_reload_settings',
    title = 'Reload the Rex config and apply the settings',
    run = function(ctx)
        rex.client.queue 'client.config.reload'
        return apply_settings(ctx)
    end,
}

-- Layouts -----------------------------------------------------------------------------------------------------------

-- Gives the first three panes of a window 25/50/25 and leaves the rest. Every horizontal split gets the ratio of the
-- summed weights of its two sides, which only depends on the tree and not on how it was built: a split's ratio is
-- relative to its own space, so the order the splits are resized in does not matter.
local function balance_three(session_id, tree)
    local weights = {}
    for index, id in ipairs(leaves(tree)) do
        weights[id] = ({ 25, 50, 25 })[index] or 25
    end
    local function weight(node)
        if node.leaf then
            return weights[node.leaf]
        end
        local before, after = weight(node.before), weight(node.after)
        if node.dir == 'vertical' then
            return math.max(before, after)
        end
        return before + after
    end
    local function walk(node)
        if node.leaf then
            return
        end
        if node.dir ~= 'vertical' then
            local before, after = weight(node.before), weight(node.after)
            rex.session.resize_pane {
                session_id = session_id,
                direction = 'horizontal',
                before_block_id = first_leaf(node.before),
                after_block_id = first_leaf(node.after),
                ratio = before / (before + after),
            }
        end
        walk(node.before)
        walk(node.after)
    end
    walk(tree)
end

local function add_pane(ctx, anchor, side, cwd)
    local result, err = rex.session.new_split {
        session_id = ctx.session_id,
        anchor_id = anchor,
        direction = 'horizontal',
        side = side,
        ratio = side == 'before' and 0.25 or 0.75,
        layout = shell_block { cwd = cwd },
    }
    if result == nil then
        fail('Could not split: ' .. tostring(err))
    end
end

rex.action {
    name = 'dot_three_panes',
    title = 'Three panes 25/50/25',
    run = function(ctx)
        local window_id = window_of(ctx.session_id, ctx.block_id)
        local tree = window_id and tree_of(ctx.session_id, window_id)
        if tree == nil then
            fail 'Could not read the layout of this tab'
        end
        local cwd = block_cwd(ctx.block_id)
        local panes = leaves(tree)

        if #panes == 1 then
            -- A quarter to the left, then a third of what is left to the right.
            add_pane(ctx, ctx.block_id, 'before', cwd)
            local result, err = rex.session.new_split {
                session_id = ctx.session_id,
                anchor_id = ctx.block_id,
                direction = 'horizontal',
                side = 'after',
                ratio = 2 / 3,
                layout = shell_block { cwd = cwd },
            }
            if result == nil then
                fail('Could not split: ' .. tostring(err))
            end
        elseif #panes == 2 then
            -- The focused pane becomes the middle one: the missing side is the one it is not on.
            local is_first = panes[1] == ctx.block_id
            if tree.dir == 'vertical' then
                -- Stacked panes become neighbours first, the upper one on the left.
                local _, err = rex.session.move_block {
                    session_id = ctx.session_id,
                    block_id = is_first and panes[2] or panes[1],
                    anchor_block_id = ctx.block_id,
                    direction = 'horizontal',
                    side = is_first and 'after' or 'before',
                }
                if err ~= nil then
                    fail('Could not rearrange the panes: ' .. tostring(err))
                end
            end
            add_pane(ctx, ctx.block_id, is_first and 'before' or 'after', cwd)
        end

        window_id = window_of(ctx.session_id, ctx.block_id)
        tree = window_id and tree_of(ctx.session_id, window_id)
        if tree == nil then
            fail 'Could not read the layout of this tab'
        end
        balance_three(ctx.session_id, tree)
    end,
}

rex.action {
    name = 'dot_split',
    title = 'Split in the current directory',
    args = { direction = 'string' },
    run = function(ctx, args)
        local down = args.direction == 'down'
        local result, err = rex.session.new_split {
            session_id = ctx.session_id,
            anchor_id = ctx.block_id,
            direction = down and 'vertical' or 'horizontal',
            side = 'after',
            layout = shell_block { cwd = block_cwd(ctx.block_id) },
            focus = true,
        }
        if result == nil then
            fail('Could not split: ' .. tostring(err))
        end
    end,
}

-- Sessions and projects ---------------------------------------------------------------------------------------------

rex.action {
    name = 'dot_setup_sessions',
    title = 'Create the project sessions',
    run = function()
        local problems = {}
        for _, project in ipairs(FIXED_SESSIONS) do
            if exec_ok { 'test', '-d', project.dir } and not find_session(project.label) then
                local ok, err = pcall(function()
                    local session_id = create_session(project.label)
                    open_project_window(session_id, project.dir, project_label(project.dir), nil)
                end)
                if not ok then
                    problems[#problems + 1] = tostring(err)
                end
            end
        end
        if #problems > 0 then
            fail(table.concat(problems, '; '))
        end
    end,
}

-- The repos and worktrees under ~/dev as `<path> TAB <label>` lines. A copy of the walk in tmux's new_project.sh
-- (repos, worktrees, bare repos; anything else is recursed into), because Lua has no directory listing and sharing the
-- script of the old setup is rejected.
local SCAN_SH = [[
label() {
  p=$1
]] .. LABEL_SH:gsub('^p=%$1\n', '') .. [[
}
scan_dir() {
  for d in "$1"/*/; do
    d="${d%/}"
    [ -d "$d" ] || continue
    if [ -e "$d/.git" ]; then
      if [ -d "$d/.git/worktrees" ] && [ -n "$(ls -A "$d/.git/worktrees" 2>/dev/null)" ]; then
        git -C "$d" worktree list --porcelain 2>/dev/null | awk '/^worktree /{print $2}'
      else
        printf '%s\n' "$d"
      fi
    elif [ -f "$d/HEAD" ] && [ -f "$d/config" ] && [ -d "$d/refs" ]; then
      printf '%s\n' "$d"
      git -C "$d" worktree list --porcelain 2>/dev/null | awk -v bare="$d" '/^worktree /{ if ($2 != bare) print $2 }'
    else
      scan_dir "$d"
    fi
  done
}
scan_dir "$1" | sort -uf | while IFS= read -r p; do
  printf '%s\t%s\n' "$p" "$(label "$p")"
done
]]

local function scan_projects()
    local ok, result = exec_ok({ 'sh', '-c', SCAN_SH, 'sh', DEV }, { timeout = 20 })
    if not ok then
        return {}
    end
    local projects = {}
    for line in result.stdout:gmatch '[^\n]+' do
        local path, label = line:match '^(.-)\t(.*)$'
        if path then
            projects[#projects + 1] = { path = path, label = label }
        end
    end
    return projects
end

rex.action {
    name = 'dot_new_project',
    title = 'New project tab',
    run = function()
        local projects = scan_projects()
        if #projects == 0 then
            M.message('No repositories under ' .. DEV)
            return
        end
        local by_path, items = {}, {}
        for _, project in ipairs(projects) do
            by_path[project.path] = project
            local relative = project.path:sub(1, #DEV + 1) == DEV .. '/' and project.path:sub(#DEV + 2) or project.path
            items[#items + 1] = { id = project.path, title = relative, icon = 'folder' }
        end
        local chosen = rex.ui.pick { title = 'New project', placeholder = 'Filter projects', items = items }
        if chosen == nil then
            return
        end
        local project = by_path[chosen]

        local sessions = {}
        for _, session in ipairs(list_sessions()) do
            if session.label and session.label:lower() ~= 'qa' then
                sessions[#sessions + 1] = { id = session.session_id, title = session.label, icon = 'terminal' }
            end
        end
        local target = rex.ui.pick {
            title = 'Session',
            placeholder = 'Pick a session or type a new name',
            items = sessions,
            allow_other = true,
        }
        if target == nil then
            return
        end

        local session_id = target
        if type(target) == 'table' then
            local name = trim(target.text or '')
            if name == '' then
                return
            end
            -- A name that differs only in case from a session uses that session.
            local existing = find_session(name)
            session_id = existing and existing.session_id or create_session(name)
        end

        local window_id = open_project_window(session_id, project.path, project.label, 'c\r')
        select_session(session_id, window_id)
    end,
}

-- Q&A ---------------------------------------------------------------------------------------------------------------

rex.action {
    name = 'dot_qa_toggle',
    title = 'Toggle the Q&A session',
    run = function(ctx)
        local qa = find_session 'qa'
        if qa and qa.session_id == ctx.session_id then
            rex.client.perform { action = 'client.navigate.back' }
            return
        end

        local session_id = qa and qa.session_id
        local window_id
        if session_id then
            -- The session outlives its Claude: with no tab left, a fresh one is opened in it.
            local windows = tiled_windows(session_id) or {}
            window_id = windows[1] and windows[1].window_id
        else
            session_id = create_session 'qa'
        end

        if window_id == nil then
            exec_ok { 'mkdir', '-p', QA_DIR }
            local command = { 'env', 'DOT_CLAUDE_QA=1' }
            for _, part in ipairs(QA_COMMAND) do
                command[#command + 1] = part
            end
            local window, err = rex.session.new_window {
                session_id = session_id,
                window_label = 'claude',
                layout = shell_block { command = command, cwd = QA_DIR },
                focus = true,
            }
            if window == nil then
                fail('Could not start the Q&A Claude: ' .. tostring(err))
            end
            window_id = window.window_id
        end
        select_session(session_id, window_id)
    end,
}

-- cd all panes ------------------------------------------------------------------------------------------------------

rex.action {
    name = 'dot_cd_popup',
    title = 'cd all panes',
    run = function(ctx)
        local result, err = M.float(ctx, {
            command = { 'sh', config_dir() .. '/bin/cd_popup.sh' },
            cwd = block_cwd(ctx.block_id),
            bounds = { 0.15, 0.3, 0.7, 0.4 },
        })
        if result == nil then
            fail('Could not open the popup: ' .. tostring(err))
        end
    end,
}

-- Run by cd_popup.sh from inside its floating pane, so ctx.block_id is the popup itself and the tab is found from it.
-- The popup is skipped: its script is a `sh` at the moment this runs.
rex.action {
    name = 'dot_cd_all_panes',
    title = 'cd all panes to a directory',
    args = { dir = 'string' },
    run = function(ctx, args)
        if not exec_ok { 'test', '-d', args.dir } then
            return
        end
        local window_id = window_of(ctx.session_id, ctx.block_id)
        local tree = window_id and tree_of(ctx.session_id, window_id)
        if tree == nil then
            fail 'Could not read the layout of this tab'
        end

        local shells = {}
        for _, id in ipairs(leaves(tree)) do
            if id ~= ctx.block_id and SHELLS[M.foreground(id)] then
                shells[#shells + 1] = id
            end
        end
        -- C-c first discards whatever is typed at the prompt, in any shell and vi mode, so the cd is not appended to it.
        -- The shell flushes pending input on the interrupt, so the cd is sent only after it has settled.
        for _, id in ipairs(shells) do
            terminal_call(id, 'input', { parts = { { key = 'ctrl+c' } } })
        end
        rex.exec { 'sleep', '0.1' }
        for _, id in ipairs(shells) do
            terminal_call(id, 'input', {
                parts = { { text = 'cd -- ' .. shell_quote(args.dir) .. ' && clear' }, { key = 'enter' } },
            })
        end
    end,
}

-- Navigation --------------------------------------------------------------------------------------------------------

--- A key function for `ctrl+h/j/k/l`: a block running one of NAVIGATORS gets the key, in any other one it moves Rex
--- focus that way without wrapping. So it does when the foreground cannot be read.
function M.navigate(direction)
    return function(ctx)
        if NAVIGATORS[M.foreground(ctx.block_id) or ''] then
            return false
        end
        rex.session.focus_direction { session_id = ctx.session_id, direction = direction, wrap = false }
        return true
    end
end

return M
