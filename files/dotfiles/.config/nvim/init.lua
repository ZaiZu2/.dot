vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
vim.g.have_nerd_font = true

vim.opt.fillchars = { vert = '▕' }
vim.opt.textwidth = 100
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.mouse = 'a'
vim.opt.showmode = false
vim.opt.clipboard = 'unnamedplus' -- :help 'clipboard'
vim.opt.breakindent = true
vim.opt.undofile = true
vim.opt.ignorecase = true -- Case-insensitive searching UNLESS \C or one or more capital letters in the search term
vim.opt.smartcase = true
vim.opt.smartindent = false
vim.opt.signcolumn = 'yes' -- Keep signcolumn on by default
vim.opt.updatetime = 250
vim.opt.timeoutlen = 1000
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.opt.inccommand = 'split' -- Preview substitutions live, as you type!
vim.opt.scrolloff = 10
vim.opt.hlsearch = true -- Set highlight on search, but clear on pressing <Esc> in normal mode
vim.opt.formatoptions = 'cqn1jp' -- help 'format-comments'
vim.opt.diffopt = { 'internal', 'filler', 'closeoff', 'indent-heuristic', 'linematch:60', 'algorithm:histogram' }
-- vim.opt.winborder = 'rounded' -- Messes up `nvim-treesitter-context` and any window scrolls


vim.diagnostic.config {
    virtual_text = { prefix = '■ ' },
}

vim.filetype.add {
    extension = {
        task = 'xml', -- ABSA specific .task files
        asql = 'sql', -- ABSA specific .sql files
        j2 = 'jinja',
        ['jinja.html'] = 'jinja',
    },
}

package.path = package.path .. ';' .. vim.fn.stdpath 'config' .. '/lsp/?.lua'

-- :help lazy.nvim.txt
local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
---@diagnostic disable-next-line: undefined-field
if not vim.uv.fs_stat(lazypath) then
    local lazyrepo = 'https://github.com/folke/lazy.nvim.git'
    vim.fn.system {
        'git',
        'clone',
        '--filter=blob:none',
        '--branch=stable',
        lazyrepo,
        lazypath,
    }
end ---@diagnostic disable-next-line: undefined-field
vim.opt.rtp:prepend(lazypath)

require 'keymaps'
require('vim._core.ui2').enable {}
require('lazy').setup('plugins', { change_detection = { notify = false } })
require 'autocmd'
require 'health'

-- vim: ts=2 sts=2 sw=2 et
