-- nex-dots for Neovim: weight and brightness instead of colour, red for errors. Follows 'background'.
vim.cmd("highlight clear")
vim.g.colors_name = "nex"
local dark = vim.o.background == "dark"
local c = dark and { bg = "#0a0a0a", up = "#161616", line = "#2a2a2a", faint = "#4c4c4c", dim = "#7a7a7a", soft = "#a4a4a4", fg = "#d4d4d4", hi = "#ffffff", red = "#e5484d", redbg = "#2a1012" }
    or { bg = "#f4f4f2", up = "#e8e8e5", line = "#d2d2ce", faint = "#b0b0ac", dim = "#747472", soft = "#50504e", fg = "#242424", hi = "#000000", red = "#c4262c", redbg = "#f6dcdc" }
local function set(names, v) for name in names:gmatch("%S+") do vim.api.nvim_set_hl(0, name, v) end end

-- no background of its own: the terminal's dots stay visible
set("Normal NormalNC SignColumn FoldColumn EndOfBuffer MsgArea", { fg = c.fg })
set("NormalFloat Pmenu", { fg = c.fg, bg = c.up })
set("FloatBorder WinSeparator VertSplit LineNr NonText Whitespace SpecialKey Conceal", { fg = c.faint })
set("FloatTitle Title Directory CursorLineNr MoreMsg ModeMsg Question", { fg = c.hi, bold = true })
set("CursorLine CursorColumn ColorColumn Folded PmenuSbar", { bg = c.up })
set("PmenuThumb", { bg = c.dim })
set("PmenuSel Visual IncSearch CurSearch WildMenu", { fg = c.bg, bg = c.hi })
set("Search MatchParen", { fg = c.hi, bg = c.line, bold = true })
set("StatusLine TabLineSel WinBar", { fg = c.hi, bold = true })
set("StatusLineNC TabLine TabLineFill WinBarNC", { fg = c.dim })
set("ErrorMsg WarningMsg Error", { fg = c.red })

set("Comment @comment", { fg = c.dim, italic = true })
set("Statement Keyword Conditional Repeat Exception Include PreProc StorageClass Structure @keyword", { fg = c.hi, bold = true })
set("Function @function @function.builtin @constructor", { fg = c.hi })
set("Identifier @variable @variable.parameter @property Operator", { fg = c.fg })
set("Type @type @module @attribute", { fg = c.soft, bold = true })
set("Constant Number Boolean Float @constant @variable.builtin", { fg = c.fg, underline = false, italic = true })
set("String Character @string", { fg = c.soft })
set("Special Delimiter @punctuation @tag.delimiter", { fg = c.dim })
set("Todo", { fg = c.bg, bg = c.hi, bold = true })
set("Underlined @markup.link", { fg = c.fg, underline = true })

set("DiffAdd", { fg = c.hi, bg = c.line })
set("DiffChange", { bg = c.up })
set("DiffText", { fg = c.hi, bg = c.line, bold = true })
set("DiffDelete", { fg = c.red, bg = c.redbg })
set("Added @diff.plus GitSignsAdd", { fg = c.hi })
set("Changed @diff.delta GitSignsChange", { fg = c.soft })
set("Removed @diff.minus GitSignsDelete DiagnosticError", { fg = c.red })
set("DiagnosticWarn", { fg = c.hi })
set("DiagnosticInfo DiagnosticHint DiagnosticOk", { fg = c.dim })
vim.api.nvim_set_hl(0, "DiagnosticUnderlineError", { undercurl = true, sp = c.red })
for _, level in ipairs({ "Warn", "Info", "Hint" }) do vim.api.nvim_set_hl(0, "DiagnosticUnderline" .. level, { undercurl = true, sp = c.dim }) end

local ansi = dark and { "#1c1c1c", "#e5484d", "#cfcfcf", "#b2b2b2", "#939393", "#a4a4a4", "#c0c0c0", "#dcdcdc", "#707070", "#ff6b6f", "#ffffff", "#d8d8d8", "#b8b8b8", "#c6c6c6", "#e0e0e0", "#ffffff" }
    or { "#dededa", "#c4262c", "#2c2c2c", "#5c5c5a", "#666664", "#585856", "#444442", "#2e2e2c", "#747472", "#a81b20", "#000000", "#3c3c3a", "#4a4a48", "#40403e", "#2a2a28", "#000000" }
for i, v in ipairs(ansi) do vim.g["terminal_color_" .. i - 1] = v end
