local utils = require 'utils'

vim.keymap.set('n', '<leader>Q', ':bp | sp | bn | bd<CR>', { desc = '[Q]uit current buffer' })
-- Esc (clears hlsearch & multicursors)
local mc_ns = vim.api.nvim_create_namespace 'nvim.multicursor'
vim.keymap.set('n', '<Esc>', function()
    vim.cmd 'noh' -- preserve default behavior, run `:nohlsearch` turning off highlighted search results
    vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
    return '<Esc>' -- with `expr = true` the string the function returns is what Neovim actually "types"
end, { expr = true })
vim.keymap.set(
    'n',
    '[d',
    function() vim.diagnostic.jump { count = -1 } end,
    { desc = 'Go to previous [d]iagnostic message' }
)
vim.keymap.set(
    'n',
    ']d',
    function() vim.diagnostic.jump { count = 1 } end,
    { desc = 'Go to next [d]iagnostic message' }
)
vim.keymap.set('n', '<leader>e', vim.diagnostic.open_float, { desc = 'Show diagnostic [e]rror messages' })
vim.keymap.set('n', '<leader>m', ':messages<CR>', { desc = 'Open [m]essages' })
vim.keymap.set('n', '<leader>D', function()
    vim.diagnostic.enable(not vim.diagnostic.is_enabled())
    print('Diagnostics were ' .. (vim.diagnostic.is_enabled() and 'enabled' or 'disabled'))
end, { desc = 'Toggle [D]iagnostics' })

vim.keymap.set({ 'n', 'v' }, '<leader>sr', utils.find_and_replace, { desc = '[s]earch and [r]eplace in file' })

vim.keymap.set('n', '<leader>F', function()
    local path = vim.fn.expand '%:p'
    vim.fn.setreg('+', path)
    print('Copied: ' .. path)
end, { desc = 'Extract full file path' })

vim.keymap.set('n', '<leader>l', function()
    local path = vim.fn.expand '%' .. ':' .. vim.fn.line '.'
    vim.fn.setreg('+', path)
    print('Copied: ' .. path)
end, { desc = 'Extract file:line' })
vim.keymap.set('v', '<leader>l', function()
    local first, last = vim.fn.line 'v', vim.fn.line '.'
    if first > last then
        first, last = last, first
    end
    local path = vim.fn.expand '%' .. ':' .. first .. '-' .. last
    vim.fn.setreg('+', path)
    print('Copied: ' .. path)
end, { desc = 'Extract selected file:line-range' })
