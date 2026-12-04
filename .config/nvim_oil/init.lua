-- Oil as a standalone file picker. Started by `o [path]` (.bashrc and
-- powershell/functions/navigation.ps1) with NVIM_APPNAME=nvim_oil.
vim.loader.enable()
-- Speed: skip the runtime's plugin/ scripts (netrw, matchit, man, ...) and
-- ShaDa. Neither kanagawa nor oil ships a plugin/ script.
vim.o.loadplugins = false
vim.o.shadafile = 'NONE'

vim.pack.add({
  'https://github.com/rebelot/kanagawa.nvim',
  'https://github.com/stevearc/oil.nvim',
}, { confirm = false })
vim.cmd.colorscheme 'kanagawa'

local oil = require 'oil'
-- Read before setup(): oil renames a directory buffer, and argv() follows it.
local arg_is_dir = vim.fn.isdirectory(vim.fn.argv(0)) == 1

-- Directories are entered, everything else goes to the OS default app.
local function open()
  local entry, dir = oil.get_cursor_entry(), oil.get_current_dir()
  if entry and dir and vim.fn.isdirectory(dir .. entry.name) == 0 then
    vim.ui.open(dir .. entry.name)
  else
    oil.select()
  end
end

oil.setup {
  view_options = { show_hidden = true, natural_order = 'fast' },
  keymaps = {
    ['<CR>'] = { callback = open, desc = 'Enter directory / open file externally' },
    ['<2-LeftMouse>'] = { callback = open, desc = 'Enter directory / open file externally' },
    ['q'] = { callback = function() vim.cmd.qa() end, desc = 'Quit' },
  },
}

-- A directory argument is taken over by oil itself. With a file argument (or
-- none) oil.open() shows the parent of the current buffer name, cursor on the
-- file, and the file itself is never read.
if not arg_is_dir then
  oil.open()
end
