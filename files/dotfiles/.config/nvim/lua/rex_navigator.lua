local M = {}

local wincmd = { left = 'h', down = 'j', up = 'k', right = 'l' }

--- True when this nvim runs in a Rex block and not inside tmux. Rex terminals set REX_BLOCK for everything started in
--- them, tmux included, so TMUX wins to keep vim-tmux-navigator working as before there.
function M.active() return (vim.env.REX_BLOCK or '') ~= '' and (vim.env.TMUX or '') == '' end

--- Moves to the nvim window in `direction`; when there is none, moves Rex focus that way without wrapping.
function M.navigate(direction)
    local window = vim.api.nvim_get_current_win()
    vim.cmd.wincmd(wincmd[direction])
    if vim.api.nvim_get_current_win() == window then
        vim.system { 'rex', 'focus', direction }
    end
end

return M
