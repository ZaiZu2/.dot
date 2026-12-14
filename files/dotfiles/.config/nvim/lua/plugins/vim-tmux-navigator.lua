-- One mapping per direction for both multiplexers: Rex when running in a Rex block, vim-tmux-navigator otherwise.
local function navigate(direction, command)
    return function()
        local rex_navigator = require 'rex_navigator'
        if rex_navigator.active() then
            rex_navigator.navigate(direction)
        else
            vim.cmd(command)
        end
    end
end

return {
    {
        'christoomey/vim-tmux-navigator',
        event = 'BufReadPre',
        cmd = {
            'TmuxNavigateLeft',
            'TmuxNavigateDown',
            'TmuxNavigateUp',
            'TmuxNavigateRight',
            'TmuxNavigatePrevious',
        },
        keys = {
            { '<c-h>', navigate('left', 'TmuxNavigateLeft') },
            { '<c-j>', navigate('down', 'TmuxNavigateDown') },
            { '<c-k>', navigate('up', 'TmuxNavigateUp') },
            { '<c-l>', navigate('right', 'TmuxNavigateRight') },
            { '<c-\\>', '<cmd><C-U>TmuxNavigatePrevious<CR>' },
        },
    },
}
