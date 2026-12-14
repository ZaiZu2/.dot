-- Rex config for the work Mac. Actions and the helpers they share live in workspace.lua; the Mac app's look is applied
-- by the dot_apply_settings action, not here, because client actions fail while the file loads.
local workspace = require 'workspace'
-- The Claude module is optional so that this part loads without it. The cost is that pcall also hides a broken
-- claude.lua; `rex config check` does not report it either.
pcall(require, 'claude')

-- Resume Claude only where I run it, so a stray Claude in another directory is not brought back after a restart.
rex.set('resume.trust.claude.dir', { '~/dev', '~/.dot', '~/.local/share/claude-qa' })

-- Prefix sequences, mirroring tmux's C-b table.
rex.bind('ctrl+b>ctrl+b', 'pane.send_key', { key = 'ctrl+b' })
rex.bind('ctrl+b>ctrl+f', 'pane.go_to')
rex.bind('ctrl+b>shift+f', 'dot_new_project')
rex.bind('ctrl+b>shift+s', 'dot_setup_sessions')
rex.bind('ctrl+b>ctrl+q', 'dot_qa_toggle')
rex.bind('ctrl+b>ctrl+d', 'dot_cd_popup')
rex.bind('ctrl+b>ctrl+l', 'pane.send_key', { key = 'ctrl+l' })
rex.bind('ctrl+b>shift+\\', 'dot_split', { direction = 'right' })
rex.bind('ctrl+b>shift+-', 'dot_split', { direction = 'down' })
rex.bind('ctrl+b>=', 'pane.balance')
rex.bind('ctrl+b>shift+=', 'dot_three_panes')
rex.bind('ctrl+b>shift+r', 'dot_reload_settings')

rex.bind('ctrl+left', 'client.tab.previous')
rex.bind('ctrl+right', 'client.tab.next')

-- ESC CR, as Ghostty's `shift+enter=text:\x1b\r`: Claude takes it as a newline.
rex.bind('shift+enter', 'pane.send_key', { key = 'alt+enter' })

-- A function binding that returns false lets the key through to the terminal, which is how nvim gets it.
rex.bind('ctrl+h', workspace.navigate 'left')
rex.bind('ctrl+j', workspace.navigate 'down')
rex.bind('ctrl+k', workspace.navigate 'up')
rex.bind('ctrl+l', workspace.navigate 'right')
