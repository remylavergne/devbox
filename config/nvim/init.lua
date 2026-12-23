vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 2
vim.opt.tabstop = 2
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.termguicolors = true
vim.opt.completeopt = {'menuone','noselect'}
vim.g.mapleader = ' '
vim.keymap.set('n','<leader>f', ':find ', {silent=false})
vim.opt.path:append('**')
vim.cmd('syntax enable')
