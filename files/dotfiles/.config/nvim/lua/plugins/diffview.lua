return {
    {
        'esmuellert/codediff.nvim',
        dependencies = { "MunifTanjim/nui.nvim" },
        cmd = "CodeDiff",
        config = function(_, opts)
            require('codediff').setup(opts)

            -- After a refresh, codediff keeps the selected group's slot when the selected file leaves it
            -- (#347), so staging a resolved conflict jumps to the next conflicting file. Stay on the
            -- resolved file in its new group instead; fall back to the upstream choice only once it is gone.
            local panel = require 'codediff.ui.refresh.panel'
            local reselect = panel.reselect
            panel.reselect = function(previous, status)
                local selected = previous.current_selection
                if selected and selected.group == 'conflicts' then
                    for _, group in ipairs { 'conflicts', 'unstaged', 'staged' } do
                        for _, file in ipairs(status[group] or {}) do
                            if file.path == selected.path then
                                return vim.tbl_extend('force', file, { group = group, git_root = previous.git_root })
                            end
                        end
                    end
                end
                return reselect(previous, status)
            end
        end,
        -- Mirrors the diffview keys under <leader>g, one level up on <leader>G.
        keys = (function()
            local function toggle_codediff(cmd)
                -- codediff keeps one session per tabpage; none in this tab means open a new one.
                local lifecycle = require 'codediff.ui.lifecycle'
                if lifecycle.get_session(vim.api.nvim_get_current_tabpage()) == nil then
                    vim.cmd(cmd)
                else
                    lifecycle.close()
                end
            end

            return {
                { '<leader>Gd', function() toggle_codediff 'CodeDiff' end,             desc = 'codediff [d]iff index' },
                { '<leader>GD', function() toggle_codediff 'CodeDiff master HEAD' end, desc = 'codediff [D]iff HEAD' },
                { '<leader>Gf', function() toggle_codediff 'CodeDiff history %' end,   desc = 'codediff diff [f]ile' },
            }
        end)(),
    },
    {
        'sindrets/diffview.nvim',
        event = 'VeryLazy',
        config = function()
            require('diffview').setup {}
            local function toggle_diffview(cmd)
                if require("diffview.lib").get_current_view() == nil then
                    vim.cmd(cmd)
                else
                    vim.cmd 'DiffviewClose'
                end
            end

            vim.keymap.set('n', '<leader>gd', function()
                toggle_diffview 'DiffviewOpen'
            end, { desc = 'git [d]iff index' })

            vim.keymap.set('n', '<leader>gD', function()
                toggle_diffview 'DiffviewOpen master..HEAD'
            end, { desc = 'git [D]iff HEAD' })

            vim.keymap.set('n', '<leader>gf', function()
                toggle_diffview 'DiffviewFileHistory %'
            end, { desc = 'git diff [f]ile' })
        end,
    },
}
