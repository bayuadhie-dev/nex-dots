-- nex-dots: use its colours unless your own config chose some
vim.api.nvim_create_autocmd("VimEnter", { once = true, nested = true, callback = function()
    if not vim.g.colors_name then vim.o.termguicolors = true; vim.cmd.colorscheme("nex") end
end })
